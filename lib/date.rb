# Date and DateTime in Ruby. Shim: CRuby's date is a C extension (date_core).
#
# Dates are proleptic Gregorian: the Julian calendar and the reform-day
# arguments (Date::ITALY and friends) are accepted and ignored. A Date keeps
# its chronological Julian Day Number; a DateTime adds the seconds into the
# day, a Rational fraction of a second and the UTC offset in seconds.
require "picoruby_on_rails/strftime"

class Date
  include Comparable

  class Error < ArgumentError; end

  MONTHNAMES = PicoRubyOnRails::Strftime::MONTHNAMES
  ABBR_MONTHNAMES = ([nil] + MONTHNAMES[1..-1].map { |m| m[0, 3] }).freeze
  DAYNAMES = PicoRubyOnRails::Strftime::DAYNAMES
  ABBR_DAYNAMES = DAYNAMES.map { |d| d[0, 3] }.freeze

  ITALY = 2299161
  ENGLAND = 2361222
  JULIAN = Float::INFINITY
  GREGORIAN = -Float::INFINITY

  UNIX_EPOCH_JD = 2440588
  MJD_EPOCH_JD = 2400001
  LD_EPOCH_JD = 2299160

  # ---- calendar arithmetic (Howard Hinnant's algorithms) ----

  def self.__civil_to_jd(y, m, d)
    y -= 1 if m <= 2
    era = (y >= 0 ? y : y - 399) / 400
    yoe = y - era * 400
    doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
    doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    era * 146097 + doe - 719468 + UNIX_EPOCH_JD
  end

  def self.__jd_to_civil(jd)
    z = jd - UNIX_EPOCH_JD + 719468
    era = (z >= 0 ? z : z - 146096) / 146097
    doe = z - era * 146097
    yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    y = yoe + era * 400
    doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    mp = (5 * doy + 2) / 153
    d = doy - (153 * mp + 2) / 5 + 1
    m = mp + (mp < 10 ? 3 : -9)
    [m <= 2 ? y + 1 : y, m, d]
  end

  def self.gregorian_leap?(y)
    (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
  end

  def self.leap?(y)
    gregorian_leap?(y)
  end

  def self.julian_leap?(y)
    y % 4 == 0
  end

  def self.__days_in_month(y, m)
    return 29 if m == 2 && gregorian_leap?(y)
    [0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m]
  end

  def self.__days_in_year(y)
    gregorian_leap?(y) ? 366 : 365
  end

  # y, m, d with negative m and d counting from the end; nil when invalid
  def self.__civil_jd(y, m, d)
    return nil unless y.is_a?(Integer) && m.is_a?(Integer) && d.is_a?(Integer)
    m += 13 if m < 0
    return nil if m < 1 || m > 12
    dim = __days_in_month(y, m)
    d += dim + 1 if d < 0
    return nil if d < 1 || d > dim
    __civil_to_jd(y, m, d)
  end

  def self.valid_civil?(y, m, d, _start = ITALY)
    !__civil_jd(y, m, d).nil?
  end

  def self.valid_date?(y, m, d, start = ITALY)
    valid_civil?(y, m, d, start)
  end

  def self.valid_ordinal?(y, yd, _start = ITALY)
    yd += __days_in_year(y) + 1 if yd < 0
    yd >= 1 && yd <= __days_in_year(y)
  end

  def self.valid_jd?(jd, _start = ITALY)
    jd.is_a?(Integer)
  end

  def self.valid_commercial?(y, w, d, _start = ITALY)
    !__commercial_jd(y, w, d).nil?
  end

  def self.__commercial_jd(y, w, d)
    d += 8 if d < 0
    return nil if d < 1 || d > 7
    # the Monday of week 1 is the Monday on or before January 4
    jan4 = __civil_to_jd(y, 1, 4)
    wday = (jan4 + 1) % 7
    monday1 = jan4 - ((wday + 6) % 7)
    if w < 0
      weeks = __weeks_in_year(y)
      w += weeks + 1
    end
    return nil if w < 1 || w > __weeks_in_year(y)
    monday1 + (w - 1) * 7 + (d - 1)
  end

  def self.__weeks_in_year(y)
    jan1 = __civil_to_jd(y, 1, 1)
    wday = (jan1 + 1) % 7
    (wday == 4 || (wday == 3 && gregorian_leap?(y))) ? 53 : 52
  end

  # ---- constructors ----

  def self.__new_jd(jd)
    obj = allocate
    obj.__send__(:__init_jd, jd)
    obj
  end

  def self.jd(jd = 0, _start = ITALY)
    raise TypeError, "invalid jd (not numeric)" unless jd.is_a?(Numeric)
    __new_jd(jd.to_i)
  end

  def self.civil(y = -4712, m = 1, d = 1, _start = ITALY)
    jd = __civil_jd(y, m, d)
    raise Error, "invalid date" unless jd
    __new_jd(jd)
  end

  def self.new(*args)
    civil(*args)
  end

  def self.ordinal(y = -4712, yd = 1, _start = ITALY)
    yd += __days_in_year(y) + 1 if yd < 0
    raise Error, "invalid date" unless valid_ordinal?(y, yd)
    __new_jd(__civil_to_jd(y, 1, 1) + yd - 1)
  end

  def self.commercial(y = -4712, w = 1, d = 1, _start = ITALY)
    jd = __commercial_jd(y, w, d)
    raise Error, "invalid date" unless jd
    __new_jd(jd)
  end

  def self.today(_start = ITALY)
    t = Time.now
    civil(t.year, t.mon, t.mday)
  end

  # ---- parsing ----

  MONTH_INDEX = Hash[ABBR_MONTHNAMES.each_with_index.map { |n, i| [n.to_s.downcase, i] }.reject { |k, _| k.empty? }]

  # The parts of str as a Hash (:year, :mon, :mday, :hour, :min, :sec,
  # :sec_fraction, :offset, :zone, :wday), for the formats Rails meets:
  # ISO 8601 and RFC 3339, RFC 2822 / HTTP dates, "15 Jan 2024",
  # "Jan 15, 2024", "2024/01/15", "01/15/2024" is not guessed.
  def self._parse(str, _comp = true)
    h = {}
    s = str.to_s.strip
    if (m = /\A(-?\d{4,})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)?\s*(Z|[+-]\d{2}:?\d{2}|UTC|GMT)?)?\z/i.match(s))
      h[:year] = m[1].to_i
      h[:mon] = m[2].to_i
      h[:mday] = m[3].to_i
      __parse_time_parts(h, m[4], m[5], m[6], m[7], m[8])
    elsif (m = /\A(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?\s*(Z|[+-]\d{2}:?\d{2})?)?\z/.match(s))
      h[:year] = m[1].to_i
      h[:mon] = m[2].to_i
      h[:mday] = m[3].to_i
      __parse_time_parts(h, m[4], m[5], m[6], nil, m[7])
    elsif (m = /\A(\d{4})\/(\d{1,2})\/(\d{1,2})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(Z|[+-]\d{2}:?\d{2}|[A-Z]{3,4})?)?\z/.match(s))
      h[:year] = m[1].to_i
      h[:mon] = m[2].to_i
      h[:mday] = m[3].to_i
      __parse_time_parts(h, m[4], m[5], m[6], nil, m[7])
    elsif (m = /\A(?:([A-Za-z]{3})[a-z]*,?\s+)?(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]{3})[a-z]*\.?,?\s+(-?\d{2,})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(Z|[+-]\d{2}:?\d{2}|[A-Z]{3,4})?)?\z/.match(s))
      h[:wday] = ABBR_DAYNAMES.index(m[1].capitalize) if m[1]
      h[:mday] = m[2].to_i
      h[:mon] = MONTH_INDEX[m[3].downcase]
      h[:year] = __year(m[4])
      __parse_time_parts(h, m[5], m[6], m[7], nil, m[8])
    elsif (m = /\A(?:([A-Za-z]{3})[a-z]*,?\s+)?([A-Za-z]{3})[a-z]*\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(-?\d{2,})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(Z|[+-]\d{2}:?\d{2}|[A-Z]{3,4})?)?\z/.match(s))
      h[:wday] = ABBR_DAYNAMES.index(m[1].capitalize) if m[1]
      h[:mon] = MONTH_INDEX[m[2].downcase]
      h[:mday] = m[3].to_i
      h[:year] = __year(m[4])
      __parse_time_parts(h, m[5], m[6], m[7], nil, m[8])
    elsif (m = /\A(?:([A-Za-z]{3})[a-z]*,?\s+)?([A-Za-z]{3})[a-z]*\s+(\d{1,2})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s+(-?\d{4})\z/.match(s))
      # asctime: "Sun Jan 15 10:20:30 2024"
      h[:wday] = ABBR_DAYNAMES.index(m[1].capitalize) if m[1]
      h[:mon] = MONTH_INDEX[m[2].downcase]
      h[:mday] = m[3].to_i
      h[:year] = m[7].to_i
      __parse_time_parts(h, m[4], m[5], m[6], nil, nil)
    elsif (m = /\A(\d{1,2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)?\s*(Z|[+-]\d{2}:?\d{2}|[A-Z]{3,4})?\z/.match(s))
      __parse_time_parts(h, m[1], m[2], m[3], m[4], m[5])
    elsif (m = /\A(\d{4})-(\d{2})\z/.match(s))
      h[:year] = m[1].to_i
      h[:mon] = m[2].to_i
    elsif (m = /\A(\d{4})\z/.match(s))
      h[:year] = m[1].to_i
    end
    h.delete(:mon) if h[:mon].nil?
    h
  end

  def self.__year(s)
    y = s.to_i
    s.size <= 2 ? (y >= 69 ? y + 1900 : y + 2000) : y
  end

  def self.__parse_time_parts(h, hour, min, sec, frac, zone)
    h[:hour] = hour.to_i if hour
    h[:min] = min.to_i if min
    h[:sec] = sec.to_i if sec
    h[:sec_fraction] = Rational(frac.to_i, 10**frac.size) if frac
    if zone
      h[:zone] = zone
      h[:offset] = __zone_to_offset(zone)
    end
    h
  end

  ZONE_OFFSETS = { "UTC" => 0, "GMT" => 0, "Z" => 0, "EST" => -18000, "EDT" => -14400,
                   "CST" => -21600, "CDT" => -18000, "MST" => -25200, "MDT" => -21600,
                   "PST" => -28800, "PDT" => -25200, "JST" => 32400, "CET" => 3600,
                   "CEST" => 7200, "BST" => 3600, "IST" => 19800 }.freeze

  def self.__zone_to_offset(zone)
    z = zone.to_s.upcase
    return ZONE_OFFSETS[z] if ZONE_OFFSETS.key?(z)
    m = /\A([+-])(\d{2}):?(\d{2})?\z/.match(z)
    return 0 unless m
    off = m[2].to_i * 3600 + m[3].to_i * 60
    m[1] == "-" ? -off : off
  end

  def self._iso8601(str)
    _parse(str)
  end

  def self._rfc3339(str)
    _parse(str)
  end

  def self._xmlschema(str)
    _parse(str)
  end

  def self._rfc2822(str)
    _parse(str)
  end
  class << self
    alias _rfc822 _rfc2822
  end

  def self._httpdate(str)
    _parse(str)
  end

  def self.__from_hash(h, str)
    raise Error, "invalid date" if h.empty?
    y = h[:year]
    m = h[:mon]
    d = h[:mday]
    if y.nil? && (m || d)
      y = today.year
    end
    raise Error, "invalid date" if y.nil?
    civil(y, m || 1, d || 1)
  end

  def self.parse(str = "-4712-01-01", comp = true, _start = ITALY)
    __from_hash(_parse(str, comp), str)
  end

  def self.iso8601(str = "-4712-01-01", _start = ITALY)
    parse(str)
  end
  class << self
    alias rfc3339 iso8601
    alias xmlschema iso8601
    alias rfc2822 iso8601
    alias rfc822 iso8601
    alias httpdate iso8601
  end

  # strptime for the conversions strftime writes
  def self._strptime(str, fmt = "%F")
    h = {}
    si = 0
    fi = 0
    s = str.to_s
    while fi < fmt.size
      fc = fmt[fi]
      if fc != "%"
        if fc == " "
          si += 1 while si < s.size && s[si] == " "
        else
          return nil unless s[si] == fc
          si += 1
        end
        fi += 1
        next
      end
      fi += 1
      conv = fmt[fi]
      conv = fmt[fi += 1] if conv == "-" || conv == "_" || conv == "0" || conv == "^" || conv == "#"
      if conv == ":"
        fi += 1
        conv = fmt[fi]
      end
      fi += 1
      case conv
      when "Y"
        m = /\A[+-]?\d+/.match(s[si..-1]) or return nil
        h[:year] = m[0].to_i
        si += m[0].size
      when "y"
        m = /\A\d{1,2}/.match(s[si..-1]) or return nil
        h[:year] = __year(m[0])
        si += m[0].size
      when "C"
        m = /\A\d{1,2}/.match(s[si..-1]) or return nil
        h[:cent] = m[0].to_i
        si += m[0].size
      when "m", "d", "e", "H", "k", "M", "S", "I", "l", "j", "u", "w", "U", "W", "V"
        m = /\A\s?\d{1,#{conv == "j" ? 3 : 2}}/.match(s[si..-1]) or return nil
        key = { "m" => :mon, "d" => :mday, "e" => :mday, "H" => :hour, "k" => :hour, "M" => :min,
                "S" => :sec, "I" => :hour, "l" => :hour, "j" => :yday, "u" => :cwday, "w" => :wday,
                "U" => :wnum0, "W" => :wnum1, "V" => :cweek }[conv]
        h[key] = m[0].to_i
        si += m[0].size
      when "L", "N"
        m = /\A\d+/.match(s[si..-1]) or return nil
        h[:sec_fraction] = Rational(m[0].to_i, 10**m[0].size)
        si += m[0].size
      when "b", "B", "h"
        m = /\A[A-Za-z]{3,}/.match(s[si..-1]) or return nil
        idx = MONTH_INDEX[m[0][0, 3].downcase] or return nil
        h[:mon] = idx
        si += m[0].size
      when "a", "A"
        m = /\A[A-Za-z]{3,}/.match(s[si..-1]) or return nil
        h[:wday] = ABBR_DAYNAMES.index(m[0][0, 3].capitalize)
        si += m[0].size
      when "p", "P"
        m = /\A[AaPp]\.?[Mm]\.?/.match(s[si..-1]) or return nil
        h[:_merid] = m[0][0].downcase == "p" ? 12 : 0
        si += m[0].size
      when "z"
        m = /\A(?:Z|[+-]\d{2}:?\d{2}(?::?\d{2})?|[A-Za-z]{3,4})/.match(s[si..-1]) or return nil
        h[:zone] = m[0]
        h[:offset] = __zone_to_offset(m[0])
        si += m[0].size
      when "Z"
        m = /\A[A-Za-z]{3,4}|\A[+-]\d{2}:?\d{2}/.match(s[si..-1]) or return nil
        h[:zone] = m[0]
        h[:offset] = __zone_to_offset(m[0])
        si += m[0].size
      when "s"
        m = /\A-?\d+/.match(s[si..-1]) or return nil
        h[:seconds] = m[0].to_i
        si += m[0].size
      when "F"
        sub = _strptime(s[si..-1], "%Y-%m-%d") or return nil
        h.merge!(sub)
        si = s.size - (sub[:leftover] || "").size
        h.delete(:leftover)
      when "T", "X"
        sub = _strptime(s[si..-1], "%H:%M:%S") or return nil
        h.merge!(sub)
        si = s.size - (sub[:leftover] || "").size
        h.delete(:leftover)
      when "R"
        sub = _strptime(s[si..-1], "%H:%M") or return nil
        h.merge!(sub)
        si = s.size - (sub[:leftover] || "").size
        h.delete(:leftover)
      when "D", "x"
        sub = _strptime(s[si..-1], "%m/%d/%y") or return nil
        h.merge!(sub)
        si = s.size - (sub[:leftover] || "").size
        h.delete(:leftover)
      when "n", "t"
        si += 1 while si < s.size && (s[si] == " " || s[si] == "\n" || s[si] == "\t")
      when "%"
        return nil unless s[si] == "%"
        si += 1
      else
        return nil
      end
    end
    if h[:_merid]
      h[:hour] = (h[:hour] || 0) % 12 + h[:_merid]
      h.delete(:_merid)
    end
    if h[:cent]
      h[:year] = h[:cent] * 100 + (h[:year] || 0) % 100
      h.delete(:cent)
    end
    h[:leftover] = s[si..-1] if si < s.size
    h
  end

  def self.strptime(str = "-4712-01-01", fmt = "%F", _start = ITALY)
    h = _strptime(str, fmt)
    raise Error, "invalid date" if h.nil? || h[:leftover]
    if h[:seconds]
      return (Time.at(h[:seconds]) rescue nil).then { |t| civil(t.year, t.mon, t.mday) }
    end
    if h[:yday] && h[:year]
      return ordinal(h[:year], h[:yday])
    end
    if h[:cweek] && h[:year]
      return commercial(h[:year], h[:cweek], h[:cwday] || 1)
    end
    __from_hash(h, str)
  end

  # ---- instance ----

  def __init_jd(jd)
    @jd = jd
  end
  private :__init_jd

  def jd
    @jd
  end

  def ajd
    Rational(2 * @jd - 1, 2)
  end

  def amjd
    ajd - Rational(4800001, 2)
  end

  def mjd
    @jd - MJD_EPOCH_JD
  end

  def ld
    @jd - LD_EPOCH_JD
  end

  def day_fraction
    Rational(0)
  end

  def __civil
    @civil ||= Date.__jd_to_civil(@jd)
  end
  protected :__civil

  def year
    __civil[0]
  end

  def mon
    __civil[1]
  end
  alias month mon

  def mday
    __civil[2]
  end
  alias day mday

  def wday
    (@jd + 1) % 7
  end

  def yday
    @jd - Date.__civil_to_jd(year, 1, 1) + 1
  end

  def cwday
    w = wday
    w.zero? ? 7 : w
  end

  def cweek
    __commercial[1]
  end

  def cwyear
    __commercial[0]
  end

  def __commercial
    y = year
    thursday = @jd - cwday + 4
    jan1 = Date.__civil_to_jd(y, 1, 1)
    if thursday < jan1
      y -= 1
      jan1 = Date.__civil_to_jd(y, 1, 1)
    elsif thursday >= jan1 + Date.__days_in_year(y)
      y += 1
      jan1 = Date.__civil_to_jd(y, 1, 1)
    end
    [y, (thursday - jan1) / 7 + 1]
  end
  private :__commercial

  def leap?
    Date.gregorian_leap?(year)
  end

  def start
    ITALY
  end

  def new_start(_start = ITALY)
    self
  end
  alias italy new_start
  alias england new_start
  alias julian new_start
  alias gregorian new_start

  def gregorian?
    true
  end

  def julian?
    false
  end

  def sunday?    = wday == 0
  def monday?    = wday == 1
  def tuesday?   = wday == 2
  def wednesday? = wday == 3
  def thursday?  = wday == 4
  def friday?    = wday == 5
  def saturday?  = wday == 6

  # ---- arithmetic ----

  def __plus_days(n)
    self.class.__new_jd(@jd + n)
  end
  protected :__plus_days

  def +(other)
    case other
    when Integer then __plus_days(other)
    when Rational, Float
      whole = other.floor
      frac = other - whole
      d = __plus_days(whole)
      frac == 0 ? d : d.__plus_fraction(frac)
    else
      raise TypeError, "expected numeric"
    end
  end

  def __plus_fraction(frac)
    DateTime.__new_parts(@jd, 0, Rational(0), 0) + frac
  end
  protected :__plus_fraction

  def -(other)
    case other
    when Date then ajd - other.ajd
    when Numeric then self + (-other)
    else raise TypeError, "expected numeric or date"
    end
  end

  def >>(n)
    raise TypeError, "expected numeric" unless n.is_a?(Integer)
    y, m, d = __civil
    total = y * 12 + (m - 1) + n
    ny = total.div(12)
    nm = total % 12 + 1
    dim = Date.__days_in_month(ny, nm)
    d = dim if d > dim
    __with_civil(ny, nm, d)
  end

  def <<(n)
    self >> -n
  end

  def __with_civil(y, m, d)
    self.class.__new_jd(Date.__civil_to_jd(y, m, d))
  end
  protected :__with_civil

  def next_day(n = 1) = self + n
  def prev_day(n = 1) = self - n
  def next_month(n = 1) = self >> n
  def prev_month(n = 1) = self << n
  def next_year(n = 1) = self >> (n * 12)
  def prev_year(n = 1) = self << (n * 12)

  def succ
    self + 1
  end
  alias next succ

  def <=>(other)
    case other
    when Date then ajd <=> other.ajd
    when Numeric then ajd <=> other
    else nil
    end
  end

  def ==(other)
    other.is_a?(Date) && (self <=> other) == 0
  end

  def ===(other)
    case other
    when Date then jd == other.jd
    when Numeric then jd == other
    else false
    end
  end

  def eql?(other)
    other.class == self.class && self == other
  end

  def hash
    ajd.hash
  end

  def step(limit, by = 1)
    return to_enum(:step, limit, by) unless block_given?
    d = self
    if by > 0
      while d <= limit
        yield d
        d += by
      end
    elsif by < 0
      while d >= limit
        yield d
        d += by
      end
    end
    self
  end

  def upto(max, &block)
    step(max, 1, &block)
  end

  def downto(min, &block)
    step(min, -1, &block)
  end

  # ---- time of day (zero for a Date) ----

  def hour = 0
  def min = 0
  alias minute min
  def sec = 0
  alias second sec
  def sec_fraction = Rational(0)
  alias second_fraction sec_fraction
  def offset = Rational(0)
  def zone = "+00:00"
  def utc_offset = 0
  def usec = 0
  def nsec = 0

  def to_i
    (@jd - UNIX_EPOCH_JD) * 86400
  end

  # ---- conversions ----

  def to_date
    Date.__new_jd(@jd)
  end

  def to_datetime
    DateTime.__new_parts(@jd, 0, Rational(0), 0)
  end

  def to_time
    Time.local(year, mon, mday)
  end

  def strftime(fmt = "%F")
    PicoRubyOnRails::Strftime.format(fmt, self)
  end

  def to_s
    strftime("%Y-%m-%d")
  end
  alias iso8601 to_s
  alias xmlschema to_s

  def rfc3339
    strftime("%Y-%m-%dT%H:%M:%S+00:00")
  end

  def rfc2822
    strftime("%a, %-d %b %Y %H:%M:%S +0000")
  end
  alias rfc822 rfc2822

  def httpdate
    strftime("%a, %d %b %Y %H:%M:%S GMT")
  end

  def jisx0301
    to_s
  end

  def asctime
    strftime("%a %b %e %H:%M:%S %Y")
  end
  alias ctime asctime

  def inspect
    "#<#{self.class}: #{self} ((#{jd}j,0s,0n),+0s,#{ITALY}j)>"
  end

  def marshal_dump
    [0, jd, 0, 0, 0, ITALY]
  end

  def marshal_load(a)
    __init_jd(a[1])
  end

  def infinite?
    false
  end

  def deconstruct_keys(keys)
    h = { year: year, month: month, day: day, yday: yday, wday: wday }
    keys ? h.select { |k, _| keys.include?(k) } : h
  end
end

class DateTime < Date
  # jd: the day; df: seconds into the day, in UTC; sf: Rational fraction
  # of a second; of: the offset from UTC in seconds
  def self.__new_parts(jd, df, sf, of)
    obj = allocate
    obj.__send__(:__init_parts, jd, df, sf, of)
    obj
  end

  def __init_parts(jd, df, sf, of)
    while df < 0
      df += 86400
      jd -= 1
    end
    while df >= 86400
      df -= 86400
      jd += 1
    end
    @jd = jd
    @df = df
    @sf = sf
    @of = of
  end
  private :__init_parts

  # offset argument: a Rational fraction of a day, a String "+09:00", or seconds
  def self.__offset_seconds(of)
    case of
    when String then Date.__zone_to_offset(of)
    when Rational then (of * 86400).to_i
    when Float then (of * 86400).round
    when Integer then of.abs > 1 ? of : of * 86400
    else 0
    end
  end

  def self.civil(y = -4712, m = 1, d = 1, h = 0, min = 0, s = 0, of = 0, _start = ITALY)
    jd = Date.__civil_jd(y, m, d)
    raise Error, "invalid date" unless jd
    h += 24 if h < 0
    min += 60 if min < 0
    s += 60 if s < 0
    raise Error, "invalid date" if h > 24 || min > 59 || s >= 61
    sf = s.is_a?(Integer) ? Rational(0) : (s.to_r - s.floor)
    s = s.floor
    offset = __offset_seconds(of)
    local = h * 3600 + min * 60 + s
    __new_parts(jd, local - offset, sf, offset)
  end

  def self.new(*args)
    civil(*args)
  end

  def self.jd(jd = 0, h = 0, min = 0, s = 0, of = 0, _start = ITALY)
    offset = __offset_seconds(of)
    __new_parts(jd.to_i, h * 3600 + min * 60 + s.floor - offset, Rational(0), offset)
  end

  def self.ordinal(y = -4712, yd = 1, h = 0, min = 0, s = 0, of = 0, _start = ITALY)
    d = Date.ordinal(y, yd)
    civil(d.year, d.mon, d.mday, h, min, s, of)
  end

  def self.commercial(y = -4712, w = 1, d = 1, h = 0, min = 0, s = 0, of = 0, _start = ITALY)
    dd = Date.commercial(y, w, d)
    civil(dd.year, dd.mon, dd.mday, h, min, s, of)
  end

  def self.now(_start = ITALY)
    t = Time.now
    civil(t.year, t.mon, t.mday, t.hour, t.min, t.sec + Rational(t.usec, 1_000_000), t.utc_offset)
  end

  def self.__from_hash(h, str)
    raise Error, "invalid date" if h.empty?
    y = h[:year] || (h[:mon] || h[:mday] ? Date.today.year : nil)
    raise Error, "invalid date" if y.nil? && h[:hour].nil?
    if y.nil?
      t = Date.today
      y = t.year
      h[:mon] ||= t.mon
      h[:mday] ||= t.mday
    end
    sec = (h[:sec] || 0) + (h[:sec_fraction] || 0)
    civil(y, h[:mon] || 1, h[:mday] || 1, h[:hour] || 0, h[:min] || 0, sec, h[:offset] || 0)
  end

  def self.parse(str = "-4712-01-01T00:00:00+00:00", comp = true, _start = ITALY)
    __from_hash(Date._parse(str, comp), str)
  end

  def self.iso8601(str = "-4712-01-01T00:00:00+00:00", _start = ITALY)
    parse(str)
  end
  class << self
    alias rfc3339 iso8601
    alias xmlschema iso8601
    alias rfc2822 iso8601
    alias rfc822 iso8601
    alias httpdate iso8601
  end

  def self.strptime(str = "-4712-01-01T00:00:00+00:00", fmt = "%FT%T%z", _start = ITALY)
    h = Date._strptime(str, fmt)
    raise Error, "invalid date" if h.nil? || h[:leftover]
    if h[:seconds]
      return __new_parts(Date::UNIX_EPOCH_JD, 0, Rational(0), 0) + Rational(h[:seconds], 86400)
    end
    __from_hash(h, str)
  end

  def __local
    @local ||= begin
      t = @df + @of
      jd = @jd
      while t < 0
        t += 86400
        jd -= 1
      end
      while t >= 86400
        t -= 86400
        jd += 1
      end
      [jd, t]
    end
  end
  private :__local

  # the civil date in the local offset
  def __civil
    @civil ||= Date.__jd_to_civil(__local[0])
  end
  protected :__civil

  def jd
    __local[0]
  end

  def ajd
    Rational(2 * @jd - 1, 2) + Rational(@df, 86400) + @sf / 86400
  end

  def day_fraction
    Rational(__local[1], 86400) + @sf / 86400
  end

  def wday
    (jd + 1) % 7
  end

  def yday
    jd - Date.__civil_to_jd(year, 1, 1) + 1
  end

  def hour
    __local[1] / 3600
  end

  def min
    (__local[1] % 3600) / 60
  end
  alias minute min

  def sec
    __local[1] % 60
  end
  alias second sec

  def sec_fraction
    @sf
  end
  alias second_fraction sec_fraction

  def usec
    (@sf * 1_000_000).to_i
  end

  def nsec
    (@sf * 1_000_000_000).to_i
  end

  def offset
    Rational(@of, 86400)
  end

  def utc_offset
    @of
  end

  def zone
    sign = @of < 0 ? "-" : "+"
    a = @of.abs
    "%s%02d:%02d" % [sign, a / 3600, (a % 3600) / 60]
  end

  def new_offset(of = 0)
    DateTime.__new_parts(@jd, @df, @sf, DateTime.__offset_seconds(of))
  end

  def to_i
    (@jd - UNIX_EPOCH_JD) * 86400 + @df
  end

  def +(other)
    case other
    when Integer then DateTime.__new_parts(@jd + other, @df, @sf, @of)
    when Rational, Float
      total = Rational(@df, 1) + @sf + other.to_r * 86400
      days = total.floor.div(86400)
      rem = total - days * 86400
      secs = rem.floor
      DateTime.__new_parts(@jd + days, secs, rem - secs, @of)
    else raise TypeError, "expected numeric"
    end
  end

  def __plus_fraction(frac)
    self + frac
  end
  protected :__plus_fraction

  def >>(n)
    y, m, d = __civil
    total = y * 12 + (m - 1) + n
    ny = total.div(12)
    nm = total % 12 + 1
    dim = Date.__days_in_month(ny, nm)
    d = dim if d > dim
    DateTime.civil(ny, nm, d, hour, min, sec + @sf, @of)
  end

  def to_date
    Date.__new_jd(jd)
  end

  def to_datetime
    self
  end

  def to_time
    t = Time.local(year, mon, mday, hour, min, sec)
    # Time.local reads the local zone; shift by the difference in offsets
    t = t + (t.utc_offset - @of) if t.respond_to?(:utc_offset) && t.utc_offset != @of
    @sf == 0 ? t : t + @sf.to_f
  end

  def strftime(fmt = "%FT%T%:z")
    PicoRubyOnRails::Strftime.format(fmt, self)
  end

  def to_s
    strftime("%Y-%m-%dT%H:%M:%S%:z")
  end

  def iso8601(n = 0)
    n > 0 ? strftime("%Y-%m-%dT%H:%M:%S.%#{n}N%:z") : to_s
  end
  alias xmlschema iso8601
  alias rfc3339 iso8601

  def rfc2822
    strftime("%a, %-d %b %Y %H:%M:%S %z")
  end
  alias rfc822 rfc2822

  def httpdate
    new_offset(0).strftime("%a, %d %b %Y %H:%M:%S GMT")
  end

  def jisx0301(n = 0)
    iso8601(n)
  end

  def inspect
    "#<DateTime: #{self} ((#{@jd}j,#{@df}s,#{nsec}n),#{@of >= 0 ? "+" : "-"}#{@of.abs}s,#{ITALY}j)>"
  end

  def hash
    ajd.hash
  end

  def marshal_dump
    [0, @jd, @df, @sf, @of, ITALY]
  end

  def marshal_load(a)
    __init_parts(a[1], a[2], a[3], a[4])
  end

  def deconstruct_keys(keys)
    h = { year: year, month: month, day: day, yday: yday, wday: wday,
          hour: hour, min: min, sec: sec, sec_fraction: sec_fraction, zone: zone }
    keys ? h.select { |k, _| keys.include?(k) } : h
  end
end

class Time
  def to_date
    Date.civil(year, mon, mday)
  end

  def to_datetime
    DateTime.civil(year, mon, mday, hour, min, sec + Rational(usec, 1_000_000), utc_offset)
  end

  def to_time
    self
  end
end
