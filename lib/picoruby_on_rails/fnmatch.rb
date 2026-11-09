# File.fnmatch and File.fnmatch? for PicoRuby, by turning the pattern into a
# Regexp: * ? [...] (with ! or ^), {a,b} under FNM_EXTGLOB, **/ under
# FNM_PATHNAME, \ escapes unless FNM_NOESCAPE. A leading . is matched by a
# wildcard only with FNM_DOTMATCH. Sent as mruby/mruby#7785.
class File
  FNM_NOESCAPE = 0x01 unless const_defined?(:FNM_NOESCAPE)
  FNM_PATHNAME = 0x02 unless const_defined?(:FNM_PATHNAME)
  FNM_DOTMATCH = 0x04 unless const_defined?(:FNM_DOTMATCH)
  FNM_CASEFOLD = 0x08 unless const_defined?(:FNM_CASEFOLD)
  FNM_EXTGLOB = 0x10 unless const_defined?(:FNM_EXTGLOB)
  FNM_SYSCASE = 0 unless const_defined?(:FNM_SYSCASE)

  unless respond_to?(:fnmatch)
    def self.fnmatch(pattern, path, flags = 0)
      re = __fnmatch_regexp(pattern.to_s, flags)
      re.match?(path.to_s)
    end

    def self.fnmatch?(pattern, path, flags = 0)
      fnmatch(pattern, path, flags)
    end

    def self.__fnmatch_regexp(pat, flags)
      pathname = flags & FNM_PATHNAME != 0
      dotmatch = flags & FNM_DOTMATCH != 0
      noescape = flags & FNM_NOESCAPE != 0
      extglob = flags & FNM_EXTGLOB != 0
      any = pathname ? "[^/]" : "."
      out = +"\\A"
      i = 0
      n = pat.size
      depth = 0
      # a wildcard at the start of a name does not match a leading dot
      seg_start = true
      while i < n
        c = pat[i]
        guard = (!dotmatch && seg_start) ? "(?!\\.)" : ""
        case c
        when "*"
          if pathname && pat[i + 1] == "*" && pat[i + 2] == "/" && seg_start
            out << (dotmatch ? "(?:[^/]*/)*" : "(?:(?!\\.)[^/]*/)*")
            i += 3
            next
          end
          i += 1 while pat[i + 1] == "*"
          out << guard << "#{any}*"
        when "?"
          out << guard << any
        when "["
          j = i + 1
          neg = pat[j] == "!" || pat[j] == "^"
          j += 1 if neg
          j += 1 if pat[j] == "]"
          j += 1 while j < n && pat[j] != "]"
          if j >= n
            out << "\\["
          else
            body = pat[(neg ? i + 2 : i + 1)...j].gsub("\\", "\\\\\\\\").gsub("[", "\\[")
            out << guard << (neg ? "[^#{body}#{pathname ? "/" : ""}]" : "[#{body}]")
            i = j
          end
        when "{"
          if extglob
            out << "(?:"
            depth += 1
          else
            out << "\\{"
          end
        when "}"
          if extglob && depth > 0
            out << ")"
            depth -= 1
          else
            out << "\\}"
          end
        when ","
          out << (extglob && depth > 0 ? "|" : ",")
        when "\\"
          if noescape
            out << "\\\\"
          else
            i += 1
            out << Regexp.escape(pat[i].to_s)
          end
        else
          out << Regexp.escape(c)
        end
        seg_start = pathname && c == "/"
        seg_start = true if c == "{" || c == ","
        i += 1
      end
      out << "\\z"
      Regexp.new(out, flags & FNM_CASEFOLD != 0 ? Regexp::IGNORECASE : 0)
    end
  end
end
