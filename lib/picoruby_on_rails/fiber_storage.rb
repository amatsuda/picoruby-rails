# Fiber[] and Fiber[]= (Ruby 3.2 fiber storage): a store per fiber that a new
# fiber starts from a copy of, as in CRuby. Active Support's EventReporter
# and IsolatedExecutionState keep their context there. Candidate for
# mruby-fiber.
class Fiber
  unless respond_to?(:[])
    def self.__por_storage
      f = Fiber.current
      f.instance_variable_get(:@__por_storage) || f.instance_variable_set(:@__por_storage, {})
    end

    def self.[](key)
      __por_storage[key]
    end

    def self.[]=(key, value)
      if value.nil?
        __por_storage.delete(key)
      else
        __por_storage[key] = value
      end
    end

    def storage
      (instance_variable_get(:@__por_storage) || {}).dup
    end

    def storage=(hash)
      instance_variable_set(:@__por_storage, hash.dup)
    end

    class << self
      alias __por_new new

      # a new fiber inherits a copy of the storage of the fiber making it
      def new(*args, storage: true, **kw, &block)
        f = kw.empty? ? __por_new(*args, &block) : __por_new(*args, **kw, &block)
        inherited = storage == true ? Fiber.__por_storage.dup : (storage || {}).dup
        f.instance_variable_set(:@__por_storage, inherited)
        f
      end
    end
  end
end
