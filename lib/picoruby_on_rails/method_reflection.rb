# Method reflection that mruby-method leaves out.
# Candidates for mruby-method.
class Module
  # the public instance method, or NameError when it is missing or not public
  unless method_defined?(:public_instance_method)
    def public_instance_method(name)
      m = instance_method(name)
      unless public_method_defined?(name)
        raise NameError, "method '#{name}' for #{self} is not public"
      end
      m
    end
  end

  # define_method with a Method or UnboundMethod body, as CRuby allows;
  # mruby takes a Proc only unless mruby-method widens it
  unless (Class.new.define_method(:x, Object.instance_method(:to_s)) rescue false)
    alias __por_define_method_proc define_method
    def define_method(name, body = nil, &block)
      if body.is_a?(UnboundMethod) || body.is_a?(Method)
        um = body.is_a?(Method) ? body.unbind : body
        __por_define_method_proc(name) { |*args, **kw, &blk| um.bind_call(self, *args, **kw, &blk) }
      elsif body
        __por_define_method_proc(name, body)
      else
        __por_define_method_proc(name, &block)
      end
    end
  end
end

