# A copy of an empty Set raised "uninitialized Set" on its first add, and
# so did Set#+ on an empty frozen Set, which copies it. Sent upstream
# (mruby/mruby, set-dup-empty).
class Set
  alias __por_initialize_copy initialize_copy

  def initialize_copy(orig)
    return __init if orig.empty?
    __por_initialize_copy(orig)
  end
end
