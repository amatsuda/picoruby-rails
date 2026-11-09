# Array#sort_by! without a block: an Enumerator that sorts in place, as
# Propshaft's `paths.sort_by!.with_index { ... }` uses it. mruby passed the
# missing block on and raised TypeError. Sent as mruby/mruby#7778; loaded
# only while the build has the bug.
class Array
  alias __por_sort_by_bang sort_by!

  def sort_by!(&block)
    return to_enum(:sort_by!) unless block
    __por_sort_by_bang(&block)
  end
end
