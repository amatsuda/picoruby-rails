# strftime in Ruby, shared by the Date shim and by Time until picoruby-time
# has one in C. `t` answers year, mon, mday, hour, min, sec, wday, yday,
# usec (or nsec), utc_offset (seconds) and zone (a String or nil); to_i for %s.
module PicoRubyOnRails
  module Strftime
    MONTHNAMES = [nil, "January", "February", "March", "April", "May", "June", "July",
                  "August", "September", "October", "November", "December"].freeze
    DAYNAMES = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"].freeze

    def self.format(fmt, t)
      out = +""
      i = 0
      n = fmt.size
      while i < n
        c = fmt[i]
        if c != "%"
          out << c
          i += 1
          next
        end
        i += 1
        break if i >= n
        # flags
        pad = nil
        upcase = false
        swapcase = false
        colons = 0
        while i < n && "-_0^#:".include?(fmt[i])
          case fmt[i]
          when "-" then pad = :none
          when "_" then pad = " "
          when "0" then pad = "0"
          when "^" then upcase = true
          when "#" then swapcase = true
          when ":" then colons += 1
          end
          i += 1
        end
        width = nil
        while i < n && fmt[i] >= "0" && fmt[i] <= "9"
          width = (width || 0) * 10 + fmt[i].to_i
          i += 1
        end
        conv = fmt[i]
        i += 1
        piece = __conv(conv, t, pad, width, colons)
        if piece.nil?
          out << "%" << (conv || "")
          next
        end
        piece = piece.upcase if upcase
        piece = (piece == piece.upcase ? piece.downcase : piece.upcase) if swapcase
        out << piece
      end
      out
    end

    def self.__num(value, default_width, default_pad, pad, width)
      pad = default_pad if pad.nil?
      width = default_width if width.nil?
      s = value.abs.to_s
      s = (pad == :none ? s : s.rjust(width - (value < 0 ? 1 : 0), pad))
      value < 0 ? "-" + s : s
    end

    def self.__str(value, pad, width)
      return value if width.nil?
      value.rjust(width, pad == "0" ? "0" : " ")
    end

    def self.__offset(t, colons, pad, width)
      off = t.utc_offset
      sign = off < 0 ? "-" : "+"
      off = off.abs
      h = off / 3600
      m = (off % 3600) / 60
      s = off % 60
      body = case colons
             when 0 then "%02d%02d" % [h, m]
             when 1 then "%02d:%02d" % [h, m]
             else "%02d:%02d:%02d" % [h, m, s]
             end
      str = sign + body
      width && width > str.size ? sign + body.rjust(width - 1, pad == " " ? " " : "0") : str
    end

    def self.__conv(conv, t, pad, width, colons)
      case conv
      when "Y" then __num(t.year, 4, "0", pad, width)
      when "C" then __num(t.year / 100, 2, "0", pad, width)
      when "y" then __num(t.year % 100, 2, "0", pad, width)
      when "m" then __num(t.mon, 2, "0", pad, width)
      when "B" then __str(MONTHNAMES[t.mon], pad, width)
      when "b", "h" then __str(MONTHNAMES[t.mon][0, 3], pad, width)
      when "d" then __num(t.mday, 2, "0", pad, width)
      when "e" then __num(t.mday, 2, " ", pad, width)
      when "j" then __num(t.yday, 3, "0", pad, width)
      when "H" then __num(t.hour, 2, "0", pad, width)
      when "k" then __num(t.hour, 2, " ", pad, width)
      when "I" then __num((t.hour % 12).zero? ? 12 : t.hour % 12, 2, "0", pad, width)
      when "l" then __num((t.hour % 12).zero? ? 12 : t.hour % 12, 2, " ", pad, width)
      when "P" then __str(t.hour < 12 ? "am" : "pm", pad, width)
      when "p" then __str(t.hour < 12 ? "AM" : "PM", pad, width)
      when "M" then __num(t.min, 2, "0", pad, width)
      when "S" then __num(t.sec, 2, "0", pad, width)
      when "L"
        digits = width || 3
        __frac(t, digits)
      when "N"
        digits = width || 9
        __frac(t, digits)
      when "z" then __offset(t, colons, pad, width)
      when "Z" then __str(t.zone || "", pad, width)
      when "A" then __str(DAYNAMES[t.wday], pad, width)
      when "a" then __str(DAYNAMES[t.wday][0, 3], pad, width)
      when "u" then __num(t.wday.zero? ? 7 : t.wday, 1, "0", pad, width)
      when "w" then __num(t.wday, 1, "0", pad, width)
      when "G" then __num(__cw(t)[0], 4, "0", pad, width)
      when "g" then __num(__cw(t)[0] % 100, 2, "0", pad, width)
      when "V" then __num(__cw(t)[1], 2, "0", pad, width)
      when "U" then __num((t.yday - 1 + 7 - t.wday) / 7, 2, "0", pad, width)
      when "W" then __num((t.yday - 1 + 7 - ((t.wday + 6) % 7)) / 7, 2, "0", pad, width)
      when "s" then __num(t.to_i, 1, "0", pad, width)
      when "n" then "\n"
      when "t" then "\t"
      when "%" then "%"
      when "c" then format("%a %b %e %H:%M:%S %Y", t)
      when "D", "x" then format("%m/%d/%y", t)
      when "F" then format("%Y-%m-%d", t)
      when "T", "X" then format("%H:%M:%S", t)
      when "R" then format("%H:%M", t)
      when "r" then format("%I:%M:%S %p", t)
      when "v" then format("%e-%^b-%Y", t)
      when "+" then format("%a %b %e %H:%M:%S %Z %Y", t)
      else nil
      end
    end

    def self.__frac(t, digits)
      nsec = t.respond_to?(:nsec) ? t.nsec : t.usec * 1000
      s = nsec.to_s.rjust(9, "0")
      digits <= 9 ? s[0, digits] : s + "0" * (digits - 9)
    end

    # ISO 8601 week-based year and week number
    def self.__cw(t)
      wday = t.wday.zero? ? 7 : t.wday
      # Thursday of this week decides the year
      yday = t.yday
      thursday = yday - wday + 4
      year = t.year
      if thursday < 1
        year -= 1
        thursday += Strftime.__days_in_year(year)
      elsif thursday > Strftime.__days_in_year(year)
        thursday -= Strftime.__days_in_year(year)
        year += 1
      end
      [year, (thursday - 1) / 7 + 1]
    end

    def self.__days_in_year(y)
      (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 ? 366 : 365
    end
  end
end
