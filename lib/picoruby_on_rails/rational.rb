# mruby-rational has no floor, ceil, truncate or round. Candidate for mruby.
class Rational
  def floor(digits = 0)
    return numerator.div(denominator) if digits == 0
    s = 10**digits
    Rational((self * s).floor, s)
  end unless method_defined?(:floor)

  def ceil(digits = 0)
    return -((-self).floor) if digits == 0
    s = 10**digits
    Rational((self * s).ceil, s)
  end unless method_defined?(:ceil)

  def truncate(digits = 0)
    negative? ? ceil(digits) : floor(digits)
  end unless method_defined?(:truncate)

  def round(digits = 0, half: :up)
    s = 10**digits
    x = self * s
    i = x.floor
    f = x - i
    q = if f > Rational(1, 2) then i + 1
        elsif f < Rational(1, 2) then i
        elsif half == :even then (i.even? ? i : i + 1)
        elsif half == :down then (x < 0 ? i + 1 : i)
        else (x < 0 ? i : i + 1)
        end
    digits == 0 ? q : Rational(q, s)
  end unless method_defined?(:round)

  def negative?
    numerator < 0
  end unless method_defined?(:negative?)

  def positive?
    numerator > 0
  end unless method_defined?(:positive?)
end
