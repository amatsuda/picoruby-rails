# The implicit conversions mruby leaves out on purpose: its C code relies
# on an argument type check never running Ruby code (doc/limitations.md),
# so String.try_convert, Array.try_convert and Hash.try_convert, which
# mruby has since d70c78312 (2026-11-28), check the type and call nothing,
# and neither will be changed: an implicit conversion there will not be accepted upstream.
#
# Hash#merge, #merge! and #update with an argument that is no Hash but has
# to_hash, which CRuby converts implicitly and mruby refuses (TypeError).
# rack-session merges ActionDispatch's Session::Options into the cookie.
class Hash
  unless ({}.merge(Class.new { def to_hash = {} }.new) rescue false)
    alias __picoruby_rails_merge merge
    alias __picoruby_rails_merge_bang merge!
    alias __picoruby_rails_update update

    def self.__picoruby_rails_hashes(others)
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
      __picoruby_rails_merge(*Hash.__picoruby_rails_hashes(others), &block)
    end

    def merge!(*others, &block)
      __picoruby_rails_merge_bang(*Hash.__picoruby_rails_hashes(others), &block)
    end

    def update(*others, &block)
      __picoruby_rails_update(*Hash.__picoruby_rails_hashes(others), &block)
    end
  end
end
