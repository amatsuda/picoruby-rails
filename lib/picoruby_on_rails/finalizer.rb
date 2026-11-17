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
