# Dir.glob and Dir.[] for PicoRuby. Shim: mruby-dir has no glob.
# Sent as mruby/mruby#7786. Patterns take *, ?, **/ (any depth), {a,b}
# and [chars]; several patterns may be given as an Array. The results are
# sorted, as CRuby's are since 3.0.
class Dir
  unless respond_to?(:glob)
    def self.glob(patterns, flags = 0, base: nil, sort: true, &block)
      list = patterns.is_a?(Array) ? patterns : [patterns]
      out = []
      i = 0
      while i < list.size
        __glob_expand_braces(list[i].to_s).each do |pat|
          __glob_one(pat, base, out)
        end
        i += 1
      end
      out.uniq!
      out.sort! if sort
      if block
        out.each(&block)
        nil
      else
        out
      end
    end

    def self.[](*patterns, base: nil, sort: true)
      glob(patterns, base: base, sort: sort)
    end

    def self.__glob_expand_braces(pat)
      m = /\A(.*?)\{([^{}]*)\}(.*)\z/m.match(pat)
      return [pat] unless m
      m[2].split(",", -1).flat_map { |alt| __glob_expand_braces(m[1] + alt + m[3]) }
    end

    def self.__glob_one(pat, base, out)
      absolute = pat.start_with?("/")
      root = absolute ? "/" : (base || ".")
      segments = pat.split("/").reject(&:empty?)
      __glob_walk(root, segments, 0, absolute ? "/" : (base ? "" : ""), out, base)
    end

    # dir: the directory being read; rel: the path prefix of the results
    def self.__glob_walk(dir, segments, idx, rel, out, base)
      if idx == segments.size
        out << (rel.empty? ? "." : rel.chomp("/"))
        return
      end
      seg = segments[idx]
      if seg == "**"
        # zero directories
        __glob_walk(dir, segments, idx + 1, rel, out, base)
        __glob_entries(dir).each do |name|
          next if name.start_with?(".")
          path = File.join(dir, name)
          if File.directory?(path)
            __glob_walk(path, segments, idx, rel + name + "/", out, base)
          end
        end
        return
      end
      if seg !~ /[*?\[]/
        path = File.join(dir, seg)
        if File.exist?(path)
          __glob_walk(path, segments, idx + 1, rel + seg + (idx + 1 < segments.size ? "/" : ""), out, base)
        end
        return
      end
      re = __glob_regexp(seg)
      __glob_entries(dir).each do |name|
        next if name.start_with?(".") && !seg.start_with?(".")
        next unless re.match?(name)
        path = File.join(dir, name)
        if idx + 1 < segments.size
          __glob_walk(path, segments, idx + 1, rel + name + "/", out, base) if File.directory?(path)
        else
          __glob_walk(path, segments, idx + 1, rel + name, out, base)
        end
      end
    end

    def self.__glob_entries(dir)
      Dir.entries(dir).reject { |e| e == "." || e == ".." }
    rescue SystemCallError, IOError, RuntimeError
      []
    end

    def self.__glob_regexp(seg)
      src = +"\\A"
      i = 0
      while i < seg.size
        c = seg[i]
        case c
        when "*" then src << "[^/]*"
        when "?" then src << "[^/]"
        when "["
          j = seg.index("]", i + 1)
          if j
            src << "[" << seg[i + 1, j - i - 1].to_s.gsub("\\", "\\\\\\\\") << "]"
            i = j
          else
            src << "\\["
          end
        else
          src << Regexp.escape(c.to_s)
        end
        i += 1
      end
      src << "\\z"
      Regexp.new(src)
    end
  end
end
