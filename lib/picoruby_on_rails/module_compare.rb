# Module#< and friends raise "compared with non class/module" in mruby-class-ext
# when the receiver is a singleton class. concurrent-ruby does
# `singleton_class < SafeInitialization`. Redefined over #ancestors until
# mruby-class-ext is fixed.
broken = begin
  Object.new.singleton_class < Comparable
  false
rescue TypeError
  true
end

if broken
  class Module
    def <(other)
      raise TypeError, "compared with non class/module" unless other.is_a?(Module)
      return false if equal?(other)
      return true if ancestors.include?(other)
      return false if other.ancestors.include?(self)
      nil
    end

    def <=(other)
      equal?(other) ? true : self < other
    end

    def >(other)
      raise TypeError, "compared with non class/module" unless other.is_a?(Module)
      other < self
    end

    def >=(other)
      equal?(other) ? true : self > other
    end

    def <=>(other)
      return 0 if equal?(other)
      return nil unless other.is_a?(Module)
      r = self < other
      return -1 if r
      return 1 if r == false && other < self
      nil
    end
  end
end
