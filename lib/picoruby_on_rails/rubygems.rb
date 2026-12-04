# The parts of RubyGems that libraries touch at load time. Shim: PicoRuby
# has no RubyGems. Kernel#gem answers from $LOAD_PATH, Gem::Version
# compares versions, Gem.ruby and Gem.bin_path name what a generator
# shells out to, and the rest are the constants code tests for.
module Gem
  VERSION = "0.0.0-por"

  class Exception < RuntimeError; end
  class GemNotFoundException < Exception; end

  class LoadError < ::LoadError
    attr_accessor :name, :requirement
  end
  class MissingSpecError < LoadError; end
  class MissingSpecVersionError < MissingSpecError; end
  class ConflictError < LoadError; end

  # A version string compared segment by segment, prerelease parts last
  class Version
    include Comparable

    def self.correct?(version)
      !!(version.to_s =~ /\A\s*[0-9]+(\.[0-9a-zA-Z]+)*(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?\s*\z/)
    end

    def self.create(input)
      case input
      when Version then input
      when nil then nil
      else new(input)
      end
    end

    def initialize(version)
      version = version.to_s.strip
      raise ArgumentError, "Malformed version number string #{version}" unless Version.correct?(version)
      @version = version.tr("-", ".pre.")
      @segments = nil
    end

    attr_reader :version
    alias to_s version

    def segments
      @segments ||= @version.scan(/[0-9]+|[a-z]+/i).map { |s| s =~ /\A\d+\z/ ? s.to_i : s }
    end

    def prerelease?
      segments.any? { |s| s.is_a?(String) }
    end

    def release
      return self unless prerelease?
      segs = segments.take_while { |s| s.is_a?(Integer) }
      Version.new(segs.empty? ? "0" : segs.join("."))
    end

    def bump
      segs = segments.take_while { |s| s.is_a?(Integer) }
      segs.pop if segs.size > 1
      segs[-1] = segs[-1] + 1
      Version.new(segs.join("."))
    end

    def canonical_segments
      segs = segments.dup
      segs.pop while segs.size > 1 && segs.last == 0
      segs
    end

    def approximate_recommendation
      segs = segments.take_while { |s| s.is_a?(Integer) }
      segs = segs[0, 2]
      segs << 0 while segs.size < 2
      "~> #{segs.join(".")}"
    end

    def <=>(other)
      other = Version.new(other) if other.is_a?(String)
      return nil unless other.is_a?(Version)
      a = segments
      b = other.segments
      i = 0
      n = a.size > b.size ? a.size : b.size
      while i < n
        x = a[i] || 0
        y = b[i] || 0
        if x.is_a?(Integer) && y.is_a?(Integer)
          c = x <=> y
        elsif x.is_a?(Integer)
          c = 1   # a number sorts after a prerelease tag
        elsif y.is_a?(Integer)
          c = -1
        else
          c = x <=> y
        end
        return c unless c == 0
        i += 1
      end
      0
    end

    def eql?(other)
      other.is_a?(Version) && @version == other.version
    end

    def hash
      @version.hash
    end

    def inspect
      "#<Gem::Version #{@version.inspect}>"
    end
  end

  # "~> 1.2", ">= 1.0, < 2" against a Version
  class Requirement
    OPS = {
      "=" => ->(v, r) { v == r },
      "!=" => ->(v, r) { v != r },
      ">" => ->(v, r) { v > r },
      "<" => ->(v, r) { v < r },
      ">=" => ->(v, r) { v >= r },
      "<=" => ->(v, r) { v <= r },
      "~>" => ->(v, r) { v >= r && v.release < r.bump },
    }

    def self.create(*inputs)
      inputs.size == 1 && inputs[0].is_a?(Requirement) ? inputs[0] : new(*inputs)
    end

    def self.default
      new(">= 0")
    end

    def self.parse(obj)
      return ["=", obj] if obj.is_a?(Version)
      m = /\A\s*(=|!=|>=|<=|>|<|~>)?\s*(.+?)\s*\z/.match(obj.to_s)
      raise ArgumentError, "Illformed requirement [#{obj.inspect}]" unless m
      [m[1] || "=", Version.new(m[2])]
    end

    attr_reader :requirements

    def initialize(*requirements)
      requirements = requirements.flatten.compact
      @requirements = requirements.empty? ? [["=", Version.new("0")]] : requirements.map { |r| Requirement.parse(r) }
      @requirements = [[">=", Version.new("0")]] if requirements.empty?
    end

    def satisfied_by?(version)
      version = Version.create(version)
      @requirements.all? { |op, req| OPS[op].call(version, req) }
    end
    alias === satisfied_by?
    alias =~ satisfied_by?

    def none?
      @requirements == [[">=", Version.new("0")]]
    end

    def to_s
      @requirements.map { |op, v| "#{op} #{v}" }.join(", ")
    end
  end

  class Specification
    attr_accessor :name, :version
    def initialize(name = nil, version = nil)
      @name = name
      @version = Version.create(version)
    end
    def self.find_by_name(name, *)
      raise MissingSpecError, "could not find '#{name}'"
    end
    def self.find_all_by_name(*) = []
  end

  class Platform
    RUBY = "ruby"
    def self.local = "picoruby"
  end

  def self.loaded_specs
    @loaded_specs ||= {}
  end

  def self.win_platform? = false
  def self.ruby_version = Version.new(RUBY_VERSION)

  # The Ruby for a program this one starts: bin/picoruby, which is bin/por,
  # PicoRuby with these shims and the load path of the bundle. Rails'
  # generators run the app's bin/rails with it, and Bundler (bundle_helper).
  def self.ruby
    @ruby ||= File.expand_path("../../bin/picoruby", __dir__)
  end

  # The executable of a gem, to run with Gem.ruby. Bundler's is exe/bundle
  # here, a Ruby file that hands over to Bundler on CRuby: a bundle is
  # installed by CRuby's RubyGems, and bin/por takes its load path from it.
  # Any other is where CRuby's RubyGems has it, since the gems on the load
  # path are CRuby's. Gem::GemNotFoundException when it has none.
  def self.bin_path(name, exec_name = nil, *_requirements)
    name = name.to_s
    exec_name = (exec_name || name).to_s
    return File.expand_path("exe/bundle", __dir__) if name == "bundler" && exec_name == "bundle"
    unless name.match?(/\A[A-Za-z0-9_.\-]+\z/) && exec_name.match?(/\A[A-Za-z0-9_.\-]+\z/)
      raise ArgumentError, "gem and executable names are words: #{name.inspect}, #{exec_name.inspect}"
    end
    path = `RUBYOPT= ruby -e 'print Gem.bin_path(ARGV[0], ARGV[1])' #{name} #{exec_name} 2>/dev/null`
    return path if $?.success? && !path.empty?
    raise GemNotFoundException, "can't find gem #{name} (>= 0) with executable #{exec_name}"
  end
  def self.path = []
  def self.dir = ""
  def self.default_dir = ""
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
  # Kernel#gem(name, *requirements): true when the library is on the load
  # path or built into PicoRuby (picoruby-sqlite3 for "sqlite3"),
  # Gem::MissingSpecError when it is not (the version is not checked).
  # A built-in is told apart by requiring it, which the caller of gem is
  # about to do anyway.
  def gem(name, *_requirements)
    return true if Gem.__on_load_path?(name.to_s)
    begin
      require name.to_s
      return true
    rescue LoadError
    end
    e = Gem::MissingSpecError.new("Could not find '#{name}' on the load path")
    e.name = name.to_s
    raise e
  end
end
