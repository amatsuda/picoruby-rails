# bigdecimal/util: #to_d on the core numerics. Shim, see lib/bigdecimal.rb.
require "bigdecimal"

class Integer
  def to_d
    BigDecimal(self)
  end
end

class Float
  def to_d(precision = 0)
    BigDecimal(self)
  end
end

class String
  def to_d
    BigDecimal.interpret_loosely(self)
  end
end

class Rational
  def to_d(precision = 0)
    BigDecimal(self)
  end
end

class NilClass
  def to_d
    BigDecimal(0)
  end
end

class BigDecimal
  def to_d
    self
  end
end
