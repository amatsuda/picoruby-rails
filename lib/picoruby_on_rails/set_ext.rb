# Enumerable#to_set is part of CRuby's set.rb but mruby-set leaves it out.
# Candidate for mruby-set.
module Enumerable
  def to_set(klass = Set, *args, &block)
    klass.new(self, *args, &block)
  end unless method_defined?(:to_set)
end

class Array
  def to_set(klass = Set, *args, &block)
    klass.new(self, *args, &block)
  end unless method_defined?(:to_set)
end
