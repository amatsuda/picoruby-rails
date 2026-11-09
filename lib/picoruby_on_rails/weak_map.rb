# ObjectSpace::WeakMap for PicoRuby: an identity map (Hash#compare_by_identity
# is not available, so the key is __id__). References are strong; on a laptop
# that only costs memory. weakref.rb and Active Support's WeakSet build on it.
# Candidate for mruby: a real WeakMap needs GC support.
module ObjectSpace
  class WeakMap
    include Enumerable

    def initialize
      @map = {}
    end

    def [](key)
      entry = @map[key.__id__]
      entry && entry[1]
    end

    def []=(key, value)
      @map[key.__id__] = [key, value]
      value
    end

    def key?(key)
      @map.key?(key.__id__)
    end
    alias include? key?
    alias member? key?

    def delete(key)
      entry = @map.delete(key.__id__)
      if entry
        entry[1]
      elsif block_given?
        yield key
      end
    end

    def keys
      @map.values.map { |entry| entry[0] }
    end

    def values
      @map.values.map { |entry| entry[1] }
    end

    def size
      @map.size
    end
    alias length size

    def each(&block)
      @map.each_value { |entry| block.call(entry[0], entry[1]) }
      self
    end
    alias each_pair each

    def each_key(&block)
      @map.each_value { |entry| block.call(entry[0]) }
      self
    end

    def each_value(&block)
      @map.each_value { |entry| block.call(entry[1]) }
      self
    end

    def inspect
      "#<ObjectSpace::WeakMap size=#{@map.size}>"
    end
  end unless const_defined?(:WeakMap)
end

# ObjectSpace::WeakKeyMap (Ruby 3.3): keys compared by eql?/hash like a Hash,
# held strongly here for the same reason as WeakMap above.
module ObjectSpace
  class WeakKeyMap
    def initialize
      @map = {}
    end

    def [](key)
      @map[key]
    end

    def []=(key, value)
      @map[key] = value
    end

    def key?(key)
      @map.key?(key)
    end

    def getkey(key)
      @map.each_key { |k| return k if k.eql?(key) }
      nil
    end

    def delete(key)
      if @map.key?(key)
        @map.delete(key)
      elsif block_given?
        yield key
      end
    end

    def clear
      @map.clear
      self
    end

    def inspect
      "#<ObjectSpace::WeakKeyMap size=#{@map.size}>"
    end
  end unless const_defined?(:WeakKeyMap)
end

# ObjectSpace.define_finalizer and undefine_finalizer. mruby has no hook
# to run Ruby when an object is collected, so a finalizer is checked and
# kept nowhere: it never runs. Action View defines one for each inline
# template, to remove its compiled method. Candidate for mruby.
module ObjectSpace
  unless respond_to?(:define_finalizer)
    def self.define_finalizer(obj, callable = nil, &block)
      callable ||= block
      unless callable.respond_to?(:call)
        raise ArgumentError, "wrong type argument #{callable.class} (should be callable)"
      end
      [0, callable]
    end

    def self.undefine_finalizer(obj)
      obj
    end
  end
end
