# Time methods picoruby-time lacks, in Ruby. Candidates for picoruby-time:
# strftime, yday, utc_offset, zone, to_a, utc, getutc, getlocal, Time.utc.
# This file covers the pure calculations; utc and Time.utc need the C side
# (a Time that remembers it is UTC) and are left out.
require "picoruby_on_rails/strftime"

class Time
  unless method_defined?(:strftime)
    def strftime(fmt)
      PicoRubyOnRails::Strftime.format(fmt, self)
    end
  end

  unless method_defined?(:yday)
    DAYS_BEFORE_MONTH = [0, 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334].freeze
    def yday
      y = year
      leap = ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) && mon > 2 ? 1 : 0
      DAYS_BEFORE_MONTH[mon] + mday + leap
    end
  end

  unless method_defined?(:utc_offset)
    # picoruby-time prints the offset at the end of to_s ("+0900")
    def utc_offset
      s = to_s
      m = /([+-])(\d\d)(\d\d)\z/.match(s)
      return 0 unless m
      off = m[2].to_i * 3600 + m[3].to_i * 60
      m[1] == "-" ? -off : off
    end
    alias gmt_offset utc_offset
    alias gmtoff utc_offset
  end

  unless method_defined?(:utc?)
    def utc?
      utc_offset == 0 && (ENV["TZ"].to_s.start_with?("UTC") || ENV["TZ"].to_s.empty?)
    end
    alias gmt? utc?
  end

  unless method_defined?(:zone)
    # the abbreviation is known only for a POSIX-style TZ ("JST-9"); a
    # region name ("Asia/Tokyo") needs the C side's tm_zone
    def zone
      tz = ENV["TZ"].to_s
      m = /\A([A-Za-z]{3,})(?:[+-]|\z)/.match(tz)
      m ? m[1] : (utc_offset == 0 ? "UTC" : nil)
    end
  end

  unless method_defined?(:nsec)
    def nsec
      usec * 1000
    end
  end

  unless method_defined?(:subsec)
    def subsec
      Rational(usec, 1_000_000)
    end
  end

  unless method_defined?(:to_a)
    def to_a
      [sec, min, hour, mday, mon, year, wday, yday, false, zone]
    end
  end

  unless method_defined?(:day)
    alias day mday
  end
  unless method_defined?(:month)
    alias month mon
  end

  unless method_defined?(:round)
    def round(digits = 0)
      return self if digits >= 6
      scale = 10**(6 - digits)
      us = usec
      rounded = ((us + scale / 2) / scale) * scale
      self + Rational(rounded - us, 1_000_000).to_f
    end
  end

  unless method_defined?(:floor)
    def floor(digits = 0)
      return self if digits >= 6
      scale = 10**(6 - digits)
      us = usec
      self - Rational(us % scale, 1_000_000).to_f
    end
  end

  unless method_defined?(:iso8601)
    def iso8601(fraction_digits = 0)
      base = strftime("%Y-%m-%dT%H:%M:%S")
      base << "." << strftime("%#{fraction_digits}N") if fraction_digits > 0
      base << (utc? ? "Z" : strftime("%:z"))
    end
    alias xmlschema iso8601
  end

  unless method_defined?(:succ)
    def succ
      self + 1
    end
  end
end
