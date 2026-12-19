# What picoruby-rubygems leaves to a program that runs CRuby's gems: Gem
# itself, Gem::Version, Gem::Requirement, Gem.setup and the rest come from
# it (the launcher's bootstrap calls Gem.setup with the app's Gemfile.lock). Added here:
# Gem.ruby and Gem.bin_path for what a generator shells out to, the
# RubyGems directories Rails' backtrace cleaner filters, and a Kernel#gem
# that also takes a library built into PicoRuby.
require "rubygems"

module Gem
  # The Ruby for a program this one starts: libexec/picoruby, PicoRuby with
  # these shims and the load path of the bundle. Rails runs the app's
  # bin/rails with it (app_loader, generators), and Bundler (bundle_helper).
  def self.ruby
    @picoruby_rails_ruby ||= File.expand_path("../../libexec/picoruby", __dir__)
  end

  # The executable of a gem, to run with Gem.ruby. Bundler's is exe/bundle
  # here, a Ruby file that hands over to Bundler on CRuby: a bundle is
  # installed by CRuby's RubyGems, and the bootstrap's Gem.setup reads it from
  # there. Any other is where CRuby's RubyGems has it, since the gems on
  # the load path are CRuby's. Gem::GemNotFoundException when it has none.
  def self.bin_path(name, exec_name = nil, *_requirements)
    name = name.to_s
    exec_name = (exec_name || name).to_s
    return File.expand_path("exe/bundle", __dir__) if name == "bundler" && exec_name == "bundle"
    # the lock's Rails, which Gem.setup activated: a path or git Rails is one
    # CRuby's RubyGems below cannot see without Bundler
    if name == "railties" && exec_name == "rails" && (spec = Gem.loaded_specs["railties"])
      return File.join(spec.gem_dir, "exe/rails")
    end
    unless name.match?(/\A[A-Za-z0-9_.\-]+\z/) && exec_name.match?(/\A[A-Za-z0-9_.\-]+\z/)
      raise ArgumentError, "gem and executable names are words: #{name.inspect}, #{exec_name.inspect}"
    end
    path = `RUBYOPT= ruby -e 'print Gem.bin_path(ARGV[0], ARGV[1])' #{name} #{exec_name} 2>/dev/null`
    return path if $?.success? && !path.empty?
    raise GemNotFoundException, "can't find gem #{name} (>= 0) with executable #{exec_name}"
  end

  # CRuby's gem directory, which the launcher puts last in GEM_PATH; Rails'
  # backtrace cleaner filters the lines under it
  def self.default_dir
    path.last || ""
  end

  def self.try_activate(_path) = false
  def self.find_files(_glob) = []

  def self.__on_load_path?(name)
    paths = $LOAD_PATH
    i = 0
    while i < paths.size
      return true if File.file?(File.expand_path("#{name}.rb", paths[i]))
      i += 1
    end
    false
  end
end

module Kernel
  alias __picoruby_rails_rubygems_gem gem
  private :__picoruby_rails_rubygems_gem

  private

  # Kernel#gem(name, *requirements): picoruby-rubygems' answer from the
  # specs Gem.setup loaded; for a gem the lock does not name, true when the
  # library is on the load path or built into PicoRuby (picoruby-sqlite3
  # for "sqlite3"), told apart by requiring it, which the caller of gem is
  # about to do anyway
  def gem(name, *requirements)
    __picoruby_rails_rubygems_gem(name, *requirements)
  rescue Gem::LoadError => e
    raise e if Gem.loaded_specs.key?(name.to_s)   # there, at another version
    return true if Gem.__on_load_path?(name.to_s)
    begin
      require name.to_s
      return true
    rescue LoadError
    end
    raise e
  end
end
