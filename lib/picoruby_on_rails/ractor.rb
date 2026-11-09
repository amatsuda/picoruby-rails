# A Ractor stand-in for code that only marks objects shareable, such as
# CRuby's unicode_normalize tables. It is not the global Ractor: Active
# Support and others take a different, Ractor-less path when the constant
# is absent, and that path is the right one for PicoRuby. There is one
# thread of execution, so make_shareable deep-freezes.
module PicoRubyOnRails
  class RactorStub
    class Error < StandardError; end
    class IsolationError < Error; end

    def self.make_shareable(obj, copy: false)
      __deep_freeze(obj)
    end

    def self.shareable?(obj)
      obj.frozen?
    end

    def self.current
      @current ||= new
    end

    def self.main
      current
    end

    # Ractor.store_if_absent(key) { value }: a process-wide store
    def self.store_if_absent(key)
      store = (@store ||= {})
      return store[key] if store.key?(key)
      store[key] = yield(key)
    end

    def self.[](key)
      (@store ||= {})[key]
    end

    def self.[]=(key, value)
      (@store ||= {})[key] = value
    end

    def self.__deep_freeze(obj)
      case obj
      when Array
        i = 0
        while i < obj.size
          __deep_freeze(obj[i])
          i += 1
        end
      when Hash
        obj.each { |k, v| __deep_freeze(k); __deep_freeze(v) }
      end
      obj.freeze
    end

    def [](key)
      (@store ||= {})[key]
    end

    def []=(key, value)
      (@store ||= {})[key] = value
    end
  end
end
