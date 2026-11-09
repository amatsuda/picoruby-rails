# Kernel#Integer and Kernel#Float with the exception: keyword.
# mruby raises TypeError on the trailing Hash. Candidate for mruby.
module Kernel
  alias __por_Integer_c Integer
  def Integer(arg, base = nil, exception: true)
    base ? __por_Integer_c(arg, base) : __por_Integer_c(arg)
  rescue ArgumentError, TypeError
    raise if exception
    nil
  end

  alias __por_Float_c Float
  def Float(arg, exception: true)
    __por_Float_c(arg)
  rescue ArgumentError, TypeError
    raise if exception
    nil
  end
end
