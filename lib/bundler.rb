# Bundler, mocked. bin/por puts Rails and its gems on $LOAD_PATH itself,
# so there is nothing to resolve or install: Bundler.setup reads the
# Gemfile and leaves the load path alone, and Bundler.require requires the
# Gemfile's gems in the groups asked for, as Bundler does. A gem whose own
# file is not on the load path (puma, a C extension) is passed over, as
# Bundler passes over a gem with nothing to autorequire.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
require "pathname"

module Bundler
  VERSION = "0.0.0-por"

  class GemfileNotFound < StandardError; end

  # One `gem` line of the Gemfile
  class Dependency
    attr_reader :name, :requirements, :groups, :platforms, :autorequire

    def initialize(name, requirements, groups, platforms, autorequire)
      @name = name
      @requirements = requirements
      @groups = groups
      @platforms = platforms
      @autorequire = autorequire
    end

    # Bundler's platform names that PicoRuby is not
    OTHER_PLATFORMS = %i[windows mswin mswin64 mingw x64_mingw jruby truffleruby]

    def current_platform?
      platforms = @platforms
      return true if platforms.empty?
      i = 0
      n = platforms.size
      while i < n
        return true unless OTHER_PLATFORMS.include?(platforms[i].to_sym)
        i += 1
      end
      false
    end
  end

  # The Gemfile's methods; only `gem` and the blocks that scope it matter
  class Dsl
    attr_reader :dependencies

    def initialize
      @dependencies = []
      @groups = [:default]
      @platforms = []
    end

    def eval_gemfile(path)
      eval(File.read(path), instance_exec { binding }, path.to_s)
    end

    def gem(name, *requirements, **opts)
      groups = opts[:group] || opts[:groups]
      groups = groups ? Array(groups).map(&:to_sym) : @groups
      platforms = @platforms + Array(opts[:platform] || opts[:platforms])
      autorequire = opts.key?(:require) ? opts[:require] : nil
      @dependencies << Dependency.new(name.to_s, requirements, groups, platforms, autorequire)
    end

    def group(*names, **_opts)
      outer = @groups
      @groups = names.map(&:to_sym)
      yield
    ensure
      @groups = outer
    end

    def platforms(*names)
      outer = @platforms
      @platforms = outer + names
      yield
    ensure
      @platforms = outer
    end
    alias platform platforms

    def source(*_args)
      yield if block_given?
    end

    def path(*_args)
      yield if block_given?
    end

    def git(*_args)
      yield if block_given?
    end

    def install_if(*_args)
      yield if block_given?
    end

    def ruby(*_args, **_opts); end
    def gemspec(**_opts); end
    def git_source(*_args); end
    def plugin(*_args, **_opts); end
  end

  def self.default_gemfile
    path = ENV["BUNDLE_GEMFILE"]
    return Pathname.new(path) if path && !path.empty?
    dir = Dir.pwd
    while true
      file = File.join(dir, "Gemfile")
      return Pathname.new(file) if File.file?(file)
      parent = File.dirname(dir)
      raise GemfileNotFound, "Could not locate Gemfile" if parent == dir
      dir = parent
    end
  end

  def self.root
    default_gemfile.dirname.expand_path
  end

  def self.dependencies
    @dependencies ||= begin
      dsl = Dsl.new
      dsl.eval_gemfile(default_gemfile)
      dsl.dependencies
    end
  end

  def self.setup(*_groups)
    dependencies
    self
  end

  def self.require(*groups)
    groups = [:default] if groups.empty?
    groups = groups.map(&:to_sym)
    deps = dependencies
    i = 0
    n = deps.size
    while i < n
      dep = deps[i]
      i += 1
      next unless dep.current_platform?
      next if (dep.groups & groups).empty?
      next if dep.autorequire == false
      names = dep.autorequire.nil? || dep.autorequire == true ? [dep.name] : Array(dep.autorequire)
      j = 0
      while j < names.size
        __require_one(dep.name, names[j], dep.autorequire.nil?)
        j += 1
      end
    end
    deps
  end

  # Bundler's rule: with no `require:` a gem may have no file of its own
  # name, and "foo-bar" is then tried as "foo/bar"; anything else that
  # fails to load is the gem's own error. One more here: a gem whose load
  # stops at a file the bundle has only as a native extension (puma's
  # puma_http11) is passed over with a warning, since PicoRuby loads no C
  # extension; a stock Gemfile keeps `gem "puma"`, and rackup serves
  # through the handler of this repo.
  def self.__require_one(gem_name, name, implicit)
    Kernel.require(name)
  rescue LoadError => e
    missing = e.message[/-- (\S+)\z/, 1]
    if missing && __native_extension?(missing)
      warn "picoruby-on-rails: #{gem_name} is not loaded: #{missing} is a C extension"
      return
    end
    raise unless implicit && e.message.end_with?(name)
    if name.include?("-")
      __require_one(gem_name, name.tr("-", "/"), implicit)
    end
  end

  # The feature is on the load path as a compiled library only
  def self.__native_extension?(feature)
    paths = $LOAD_PATH
    i = 0
    n = paths.size
    while i < n
      base = File.join(paths[i], feature)
      return true if File.file?("#{base}.bundle") || File.file?("#{base}.so")
      i += 1
    end
    false
  end

  def self.with_original_env
    yield
  end

  def self.with_unbundled_env
    yield
  end
  class << self
    alias with_clean_env with_unbundled_env
  end
end
