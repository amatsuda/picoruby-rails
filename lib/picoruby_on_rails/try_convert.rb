# String.try_convert, Array.try_convert and Hash.try_convert: the object
# when it is one, what its to_str / to_ary / to_hash gives, or nil. mruby
# has none (it has no implicit conversion); the uri gem's URI() calls
# String.try_convert.
{ String => :to_str, Array => :to_ary, Hash => :to_hash }.each do |klass, conv|
  next if klass.respond_to?(:try_convert)
  klass.define_singleton_method(:try_convert) do |obj|
    if klass === obj
      obj
    elsif obj.respond_to?(conv)
      r = obj.__send__(conv)
      unless r.nil? || klass === r
        raise TypeError, "can't convert #{obj.class} to #{klass} (#{obj.class}##{conv} gives #{r.class})"
      end
      r
    end
  end
end

# Array#to_ary, the identity CRuby has. mruby leaves it out on purpose (it
# has no implicit conversion, doc/limitations.md), but libraries test for
# it: Action View renders an object that responds to to_ary as a
# collection (render @items). mruby itself never calls it.
class Array
  def to_ary
    self
  end unless method_defined?(:to_ary)
end

# Hash#merge, #merge! and #update with an argument that is no Hash but has
# to_hash, which CRuby converts implicitly and mruby refuses (TypeError).
# rack-session merges ActionDispatch's Session::Options into the cookie.
class Hash
  unless ({}.merge(Class.new { def to_hash = {} }.new) rescue false)
    alias __por_merge merge
    alias __por_merge_bang merge!
    alias __por_update update

    def self.__por_hashes(others)
      i = 0
      n = others.size
      while i < n
        o = others[i]
        others[i] = o.to_hash if !(Hash === o) && o.respond_to?(:to_hash)
        i += 1
      end
      others
    end

    def merge(*others, &block)
      __por_merge(*Hash.__por_hashes(others), &block)
    end

    def merge!(*others, &block)
      __por_merge_bang(*Hash.__por_hashes(others), &block)
    end

    def update(*others, &block)
      __por_update(*Hash.__por_hashes(others), &block)
    end
  end
end
