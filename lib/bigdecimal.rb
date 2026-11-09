# BigDecimal on top of Rational. Shim: CRuby's bigdecimal is a C extension.
#
# A BigDecimal holds an exact Rational and formats it as a decimal. The
# arithmetic is exact (a quotient such as 1/3 stays a Rational and is
# rounded only when printed), which is more than CRuby's limited-precision
# division gives, so results can differ in the last digits. NaN and the
# infinities are represented with a flag and support comparison, sign and
# predicates only.
require "picoruby_on_rails/rational"

class BigDecimal < Numeric
  include Comparable

  ROUND_MODE      = 256
  ROUND_UP        = 1
  ROUND_DOWN      = 2
  ROUND_HALF_UP   = 3
  ROUND_HALF_DOWN = 4
  ROUND_CEILING   = 5
  ROUND_FLOOR     = 6
  ROUND_HALF_EVEN = 7

  SIGN_NaN                = 0
  SIGN_POSITIVE_ZERO      = 1
  SIGN_NEGATIVE_ZERO      = -1
  SIGN_POSITIVE_FINITE    = 2
  SIGN_NEGATIVE_FINITE    = -2
  SIGN_POSITIVE_INFINITE  = 3
  SIGN_NEGATIVE_INFINITE  = -3

  EXCEPTION_ALL       = 255
  EXCEPTION_NaN       = 2
  EXCEPTION_INFINITY  = 1
  EXCEPTION_UNDERFLOW = 4
  EXCEPTION_OVERFLOW  = 1
  EXCEPTION_ZERODIVIDE = 16

  VERSION = "3.1.0-por"

  # digits kept when a non-terminating quotient is printed
  PRINT_DIGITS = 20

  @@rounding = ROUND_HALF_UP
  @@limit = 0

  def self.mode(kind, value = nil)
    if kind == ROUND_MODE
      @@rounding = value if value
      @@rounding
    else
      0
    end
  end

  def self.limit(n = nil)
    old = @@limit
    @@limit = n if n
    old
  end

  def self.double_fig
    16
  end

  def self.save_rounding_mode
    old = @@rounding
    yield
  ensure
    @@rounding = old
  end

  def self.save_exception_mode
    yield
  end

  def self.save_limit
    old = @@limit
    yield
  ensure
    @@limit = old
  end

  def self.interpret_loosely(str)
    __parse(str.to_s, false)
  end

  # value: a Rational, or one of :nan, :inf, :ninf
  def self.__new(value)
    obj = allocate
    obj.__send__(:__init, value)
    obj
  end

  def self.__parse(str, strict)
    s = str.strip.delete("_")
    case s
    when "NaN" then return __new(:nan)
    when "Infinity", "+Infinity" then return __new(:inf)
    when "-Infinity" then return __new(:ninf)
    end
    m = /\A([+-])?(\d*)(?:\.(\d*))?(?:[eEdD]([+-]?\d+))?/.match(s)
    whole = m ? m[2] : ""
    frac = m ? (m[3] || "") : ""
    if m.nil? || (whole.empty? && frac.empty?) || (strict && m[0] != s)
      raise ArgumentError, "invalid value for BigDecimal(): #{str.inspect}" if strict
      return __new(Rational(0))
    end
    digits = (whole + frac)
    r = Rational(digits.empty? ? 0 : digits.to_i, 10**frac.size)
    exp = m[4] ? m[4].to_i : 0
    r *= Rational(10)**exp if exp != 0
    r = -r if m[1] == "-"
    __new(r)
  end

  def __init(value)
    if value.is_a?(Symbol)
      @special = value
      @r = Rational(0)
    else
      @special = nil
      @r = value
    end
  end
  private :__init

  def __r
    @r
  end

  def __special
    @special
  end

  # ---- conversions in ----

  def self.__coerce(other, precision = nil)
    case other
    when BigDecimal then other
    when Integer then __new(Rational(other))
    when Rational then __new(other)
    when Float
      return __new(:nan) if other.nan?
      return __new(other > 0 ? :inf : :ninf) if other.infinite?
      __parse(other.to_s, true)
    when String then __parse(other, true)
    else
      if other.respond_to?(:to_r)
        __new(other.to_r)
      else
        raise TypeError, "can't convert #{other.class} into BigDecimal"
      end
    end
  end

  # ---- predicates ----

  def nan?
    @special == :nan
  end

  def infinite?
    case @special
    when :inf then 1
    when :ninf then -1
    end
  end

  def finite?
    @special.nil?
  end

  def zero?
    finite? && @r == 0
  end

  def nonzero?
    zero? ? nil : self
  end

  def negative?
    sign < 0
  end

  def positive?
    sign > 0
  end

  def sign
    case @special
    when :nan then SIGN_NaN
    when :inf then SIGN_POSITIVE_INFINITE
    when :ninf then SIGN_NEGATIVE_INFINITE
    else
      if @r == 0 then SIGN_POSITIVE_ZERO
      elsif @r > 0 then SIGN_POSITIVE_FINITE
      else SIGN_NEGATIVE_FINITE
      end
    end
  end

  # ---- comparison ----

  def <=>(other)
    return nil if nan?
    o = BigDecimal.__coerce(other) rescue (return nil)
    return nil if o.nan?
    a = infinite? || 0
    b = o.infinite? || 0
    return a <=> b if a != 0 || b != 0
    @r <=> o.__r
  end

  def ==(other)
    r = (self <=> other)
    r == 0
  end
  alias === ==
  alias eql? ==

  def hash
    finite? ? @r.hash : @special.hash
  end

  def coerce(other)
    [BigDecimal.__coerce(other), self]
  end

  # ---- arithmetic ----

  def __arith(other)
    o = BigDecimal.__coerce(other)
    return BigDecimal.__new(:nan) if nan? || o.nan?
    yield o
  end
  private :__arith

  def +(other)
    __arith(other) do |o|
      if finite? && o.finite? then BigDecimal.__new(@r + o.__r)
      elsif finite? then o
      elsif o.finite? || @special == o.__special then self
      else BigDecimal.__new(:nan)
      end
    end
  end

  def -(other)
    self + (-BigDecimal.__coerce(other))
  end

  def -@
    case @special
    when :inf then BigDecimal.__new(:ninf)
    when :ninf then BigDecimal.__new(:inf)
    when :nan then self
    else BigDecimal.__new(-@r)
    end
  end

  def +@
    self
  end

  def *(other)
    __arith(other) do |o|
      if finite? && o.finite?
        BigDecimal.__new(@r * o.__r)
      else
        s = sign <=> 0
        t = o.sign <=> 0
        return BigDecimal.__new(:nan) if s == 0 || t == 0
        BigDecimal.__new(s * t > 0 ? :inf : :ninf)
      end
    end
  end

  def /(other)
    __arith(other) do |o|
      if finite? && o.finite?
        raise ZeroDivisionError, "divided by 0" if o.zero?
        BigDecimal.__new(@r / o.__r)
      elsif finite?
        BigDecimal.__new(Rational(0))
      elsif o.finite?
        BigDecimal.__new((sign <=> 0) * (o.negative? ? -1 : 1) > 0 ? :inf : :ninf)
      else
        BigDecimal.__new(:nan)
      end
    end
  end
  alias quo /

  def div(other, digits = nil)
    if digits.nil?
      q = self / other
      q.finite? ? q.floor : q
    elsif digits == 0
      self / other
    else
      (self / other).round(digits - (self / other).exponent, ROUND_DOWN)
    end
  end

  def %(other)
    o = BigDecimal.__coerce(other)
    return BigDecimal.__new(:nan) unless finite? && o.finite?
    raise ZeroDivisionError, "divided by 0" if o.zero?
    BigDecimal.__new(@r - (@r / o.__r).floor * o.__r)
  end
  alias modulo %

  def remainder(other)
    o = BigDecimal.__coerce(other)
    return BigDecimal.__new(:nan) unless finite? && o.finite?
    BigDecimal.__new(@r - (@r / o.__r).truncate * o.__r)
  end

  def divmod(other)
    [div(other), self % other]
  end

  def **(n)
    return BigDecimal.__new(:nan) if nan?
    if n.is_a?(Integer)
      finite? ? BigDecimal.__new(@r**n) : (n == 0 ? BigDecimal.__new(Rational(1)) : self)
    else
      BigDecimal.__coerce(to_f**n.to_f)
    end
  end
  alias power **

  def abs
    negative? ? -self : self
  end

  def sqrt(_n = nil)
    raise FloatDomainError, "sqrt of negative value" if negative?
    BigDecimal.__coerce(Math.sqrt(to_f))
  end

  # ---- rounding ----

  # n digits after the point (negative: before). The result is an Integer
  # unless n is positive, as CRuby does.
  def round(n = nil, mode = nil)
    return __round_special(n) unless finite?
    mode = __mode(mode || @@rounding)
    r = __round_rational(@r, n || 0, mode)
    n && n > 0 ? BigDecimal.__new(r) : r.to_i
  end

  def floor(n = nil)
    return __round_special(n) unless finite?
    n.nil? ? @r.floor : BigDecimal.__new(__round_rational(@r, n, ROUND_FLOOR))
  end

  def ceil(n = nil)
    return __round_special(n) unless finite?
    n.nil? ? @r.ceil : BigDecimal.__new(__round_rational(@r, n, ROUND_CEILING))
  end

  def truncate(n = nil)
    return __round_special(n) unless finite?
    n.nil? ? @r.truncate : BigDecimal.__new(__round_rational(@r, n, ROUND_DOWN))
  end

  # the integer part, as a BigDecimal
  def fix
    finite? ? BigDecimal.__new(Rational(@r.truncate)) : self
  end

  def frac
    finite? ? BigDecimal.__new(@r - @r.truncate) : self
  end

  def __round_special(n)
    raise FloatDomainError, "Computation results in '#{to_s}'" if n.nil?
    self
  end
  private :__round_special

  def __mode(mode)
    case mode
    when Integer then mode
    when :up then ROUND_UP
    when :down, :truncate then ROUND_DOWN
    when :half_up, :default then ROUND_HALF_UP
    when :half_down then ROUND_HALF_DOWN
    when :half_even, :banker then ROUND_HALF_EVEN
    when :ceiling, :ceil then ROUND_CEILING
    when :floor then ROUND_FLOOR
    else raise ArgumentError, "invalid rounding mode (#{mode.inspect})"
    end
  end
  private :__mode

  def __round_rational(r, n, mode)
    scale = Rational(10)**n
    x = r * scale
    i = x.floor
    f = x - i
    q = case mode
        when ROUND_FLOOR then i
        when ROUND_CEILING then f == 0 ? i : i + 1
        when ROUND_DOWN then x < 0 && f != 0 ? i + 1 : i
        when ROUND_UP then f == 0 ? i : (x < 0 ? i : i + 1)
        when ROUND_HALF_UP
          if f > Rational(1, 2) then i + 1
          elsif f < Rational(1, 2) then i
          else x < 0 ? i : i + 1
          end
        when ROUND_HALF_DOWN
          if f > Rational(1, 2) then i + 1
          elsif f < Rational(1, 2) then i
          else x < 0 ? i + 1 : i
          end
        when ROUND_HALF_EVEN
          if f > Rational(1, 2) then i + 1
          elsif f < Rational(1, 2) then i
          else i.even? ? i : i + 1
          end
        else raise ArgumentError, "invalid rounding mode (#{mode})"
        end
    Rational(q) / scale
  end
  private :__round_rational

  # ---- conversions out ----

  def to_i
    raise FloatDomainError, "Computation results in '#{to_s}'" unless finite?
    @r.truncate
  end
  alias to_int to_i

  def to_f
    case @special
    when :nan then Float::NAN
    when :inf then Float::INFINITY
    when :ninf then -Float::INFINITY
    else @r.to_f
    end
  end

  def to_r
    raise FloatDomainError, "Computation results in '#{to_s}'" unless finite?
    @r
  end

  def to_d
    self
  end

  def to_digits
    to_s("F")
  end

  # the decimal digits and the exponent such that self = 0.DIGITS * 10**exponent
  def __digits
    return ["0", 0] if @r == 0
    num = @r.numerator.abs
    den = @r.denominator
    # terminating when the denominator has only the factors 2 and 5
    d = den
    twos = 0
    fives = 0
    while d % 2 == 0
      d /= 2
      twos += 1
    end
    while d % 5 == 0
      d /= 5
      fives += 1
    end
    if d == 1
      scale = twos > fives ? twos : fives
      digits = (num * 10**scale / den).to_s
      exp = digits.size - scale
    else
      # non-terminating: PRINT_DIGITS significant digits, rounded half up
      int_part = num / den
      exp = int_part.to_s.size
      exp = 0 if int_part == 0
      if int_part == 0
        # leading zeros after the point count against the exponent
        t = num
        while t * 10 < den
          t *= 10
          exp -= 1
        end
      end
      shift = PRINT_DIGITS - exp
      scaled = Rational(num * 10**shift, den)
      q = scaled.floor
      q += 1 if scaled - q >= Rational(1, 2)
      digits = q.to_s
      if digits.size > PRINT_DIGITS
        exp += digits.size - PRINT_DIGITS
      end
      digits = digits[0, PRINT_DIGITS] if digits.size > PRINT_DIGITS
    end
    digits = digits.sub(/0+\z/, "")
    digits = "0" if digits.empty?
    [digits, exp]
  end
  protected :__digits

  def exponent
    return 0 unless finite?
    __digits[1]
  end

  def precision
    return 0 unless finite? && @r != 0
    digits, exp = __digits
    exp > digits.size ? exp : digits.size
  end

  def scale
    return 0 unless finite? && @r != 0
    digits, exp = __digits
    n = digits.size - exp
    n < 0 ? 0 : n
  end

  def precision_scale
    [precision, scale]
  end

  def n_significant_digits
    finite? && @r != 0 ? __digits[0].size : 0
  end

  def precs
    [precision, precision + 9]
  end

  # to_s -> "0.15e1"; to_s("F") -> "1.5"; to_s("+F") with a plus sign;
  # a leading number groups the fraction digits with spaces
  def to_s(fmt = nil)
    case @special
    when :nan then return "NaN"
    when :inf then return "Infinity"
    when :ninf then return "-Infinity"
    end
    return (@r.negative? ? "-0.0" : "0.0") if @r == 0
    fmt = fmt.to_s
    plus = fmt.start_with?("+") ? "+" : (fmt.start_with?(" ") ? " " : "")
    sign_str = @r < 0 ? "-" : plus
    digits, exp = __digits
    if fmt.include?("F") || fmt.include?("f")
      if @r == 0
        body = "0.0"
      elsif exp <= 0
        body = "0." + ("0" * -exp) + digits
      elsif exp >= digits.size
        body = digits + ("0" * (exp - digits.size)) + ".0"
      else
        body = digits[0, exp] + "." + digits[exp, digits.size - exp]
      end
      group = fmt.to_i
      if group > 0
        int_s, frac_s = body.split(".", 2)
        frac_s = frac_s.scan(/.{1,#{group}}/).join(" ")
        body = "#{int_s}.#{frac_s}"
      end
      sign_str + body
    else
      sign_str + "0." + digits + "e" + exp.to_s
    end
  end

  def inspect
    to_s
  end

  def _dump(_level = nil)
    "#{precision}:#{to_s}"
  end

  def self._load(str)
    BigDecimal(str.split(":", 2).last)
  end

  def clone
    self
  end

  def dup
    self
  end

  def add(other, digits)
    r = self + other
    digits > 0 && r.finite? ? r.round(digits - r.exponent) : r
  end

  def sub(other, digits)
    r = self - other
    digits > 0 && r.finite? ? r.round(digits - r.exponent) : r
  end

  def mult(other, digits)
    r = self * other
    digits > 0 && r.finite? ? r.round(digits - r.exponent) : r
  end

  INFINITY = __new(:inf)
  NAN = __new(:nan)
end

module Kernel
  def BigDecimal(value, precision = nil, exception: true)
    BigDecimal.__coerce(value, precision)
  rescue ArgumentError, TypeError
    raise if exception
    nil
  end
end

# mruby's Integer and Float operators do not call coerce on a right operand
# of another class, and its Math functions do not call to_f on a Numeric.
# Candidates for mruby. Here BigDecimal is handled by name.
class Integer
  alias __por_bd_add +
  alias __por_bd_sub -
  alias __por_bd_mul *
  alias __por_bd_div /
  alias __por_bd_cmp <=>
  def +(o); o.is_a?(BigDecimal) ? BigDecimal(self) + o : __por_bd_add(o); end
  def -(o); o.is_a?(BigDecimal) ? BigDecimal(self) - o : __por_bd_sub(o); end
  def *(o); o.is_a?(BigDecimal) ? BigDecimal(self) * o : __por_bd_mul(o); end
  def /(o); o.is_a?(BigDecimal) ? BigDecimal(self) / o : __por_bd_div(o); end
  def <=>(o); o.is_a?(BigDecimal) ? (BigDecimal(self) <=> o) : __por_bd_cmp(o); end
end

class Float
  alias __por_bd_add +
  alias __por_bd_sub -
  alias __por_bd_mul *
  alias __por_bd_div /
  alias __por_bd_cmp <=>
  def +(o); o.is_a?(BigDecimal) ? BigDecimal(self) + o : __por_bd_add(o); end
  def -(o); o.is_a?(BigDecimal) ? BigDecimal(self) - o : __por_bd_sub(o); end
  def *(o); o.is_a?(BigDecimal) ? BigDecimal(self) * o : __por_bd_mul(o); end
  def /(o); o.is_a?(BigDecimal) ? BigDecimal(self) / o : __por_bd_div(o); end
  def <=>(o); o.is_a?(BigDecimal) ? (BigDecimal(self) <=> o) : __por_bd_cmp(o); end
end

module Math
  class << self
    [:log10, :log2, :log, :sqrt, :exp, :sin, :cos, :tan, :atan, :floor].each do |name|
      next unless method_defined?(name)
      alias_method :"__por_bd_#{name}", name
      define_method(name) do |x, *rest|
        x = x.to_f if x.is_a?(BigDecimal)
        __send__(:"__por_bd_#{name}", x, *rest)
      end
    end
  end
end
