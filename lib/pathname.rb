# Pathname for PicoRuby. In CRuby 4.x Pathname is core: most of it is Ruby
# (pathname_builtin.rb in the ruby repository), the rest is C (pathname.c),
# and the stdlib pathname.rb only adds find, rmtree and mktmpdir. This loads
# the builtin from a CRuby checkout (POR_PATHNAME_BUILTIN), defines the C
# methods in Ruby for a POSIX host, then loads the stdlib file.
unless Object.const_defined?(:Pathname) && Pathname.method_defined?(:cleanpath)
  load(ENV["POR_PATHNAME_BUILTIN"] || "/Users/a_matsuda/src/github.com/ruby/ruby/pathname_builtin.rb")

  class Pathname
    # pathname.c, for "/" as the only separator
    def <=>(other)
      return nil unless other.is_a?(Pathname)
      # "/" sorts before every other character, as in CRuby
      @path.tr("/", "\0") <=> other.to_s.tr("/", "\0")
    end

    def sub(*args, &block)
      if block
        self.class.new(@path.sub(*args) { |*m| block.call(*m) })
      else
        self.class.new(@path.sub(*args))
      end
    end

    def sub_ext(repl)
      ext = File.extname(@path)
      self.class.new(@path.chomp(ext) + repl)
    end

    def root?
      chop_basename(@path).nil? && @path.include?("/")
    end

    def absolute?
      @path.start_with?("/")
    end

    private

    def same_paths?(a, b)
      a == b
    end

    def has_separator?(path)
      path.include?("/")
    end

    # [the part before the last name, the last name], or nil at the root
    def chop_basename(path)
      base = File.basename(path)
      return nil if base.empty? || base == "/"
      [path[0, path.rindex(base)], base]
    end

    def split_names(path)
      names = []
      while (r = chop_basename(path))
        path, basename = r
        names.unshift(basename)
      end
      [path, names]
    end

    def has_trailing_separator?(path)
      r = chop_basename(path)
      return false unless r
      pre, basename = r
      pre.length + basename.length < path.length
    end

    def add_trailing_separator(path)
      File.basename(path + "a") == "a" ? path : File.join(path, "")
    end

    def del_trailing_separator(path)
      if (r = chop_basename(path))
        pre, basename = r
        pre + basename
      elsif (m = /\/+\z/.match(path))
        m.pre_match + File.dirname(path)[/\/*\z/]
      else
        path
      end
    end
  end

  # the stdlib part, wherever it is on the load path after this file
  stdlib = $LOAD_PATH.map { |d| File.join(d, "pathname.rb") }.find { |f| f != __FILE__ && File.exist?(f) }
  load stdlib if stdlib
end
