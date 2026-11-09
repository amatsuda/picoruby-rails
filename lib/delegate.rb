# Delegator / SimpleDelegator / DelegateClass. Shim: pure-Ruby stdlib not
# shipped with PicoRuby. Forwarding is done through method_missing rather than
# by copying every public method, which keeps it independent of
# Module#public_instance_methods.
class Delegator < BasicObject
  # BasicObject does not see Object's constants; CRuby's delegate.rb has the
  # same hook, and Active Support reopens Delegator with `include ActiveSupport::Tryable`.
  def self.const_missing(n)
    ::Object.const_get(n)
  end

  def initialize(obj)
    __setobj__(obj)
  end

  def method_missing(m, *args, &block)
    target = __getobj__
    if target.respond_to?(m)
      target.__send__(m, *args, &block)
    else
      ::Kernel.raise ::NoMethodError, "undefined method '#{m}' for #{target.inspect}"
    end
  end

  def respond_to_missing?(m, include_private = false)
    __getobj__.respond_to?(m, include_private)
  end

  def respond_to?(m, include_private = false)
    return true if m == :__getobj__ || m == :__setobj__
    __getobj__.respond_to?(m, include_private)
  end

  def ==(obj)
    obj.equal?(self) || __getobj__ == obj
  end

  def !=(obj)
    !(self == obj)
  end

  def !
    !__getobj__
  end

  def eql?(obj)
    obj.equal?(self) || __getobj__.eql?(obj)
  end

  def to_s; __getobj__.to_s; end
  def inspect; __getobj__.inspect; end
  def hash; __getobj__.hash; end
  def class; (class << self; self; end).superclass; end
  def is_a?(k); ::Kernel.instance_method(:is_a?).bind(self).call(k) || __getobj__.is_a?(k); end
  alias kind_of? is_a?
  def instance_of?(k); ::Kernel.instance_method(:instance_of?).bind(self).call(k); end
  def nil?; __getobj__.nil?; end
  def frozen?; __getobj__.frozen?; end
  def freeze; __getobj__.freeze; self; end
  def instance_variable_get(n); ::Kernel.instance_method(:instance_variable_get).bind(self).call(n); end
  def instance_variable_set(n, v); ::Kernel.instance_method(:instance_variable_set).bind(self).call(n, v); end
  def instance_variables; ::Kernel.instance_method(:instance_variables).bind(self).call; end
  def object_id; ::Kernel.instance_method(:object_id).bind(self).call; end
  def send(m, *a, &b); __send__(m, *a, &b); end
  def public_send(m, *a, &b); __send__(m, *a, &b); end
  def tap; yield self; self; end
  def then; yield self; end
  def instance_eval(*a, &b); ::Kernel.instance_method(:instance_eval).bind(self).call(*a, &b); end
  def instance_exec(*a, &b); ::Kernel.instance_method(:instance_exec).bind(self).call(*a, &b); end
  def respond_to_missing?(*); false; end

  # The public instance methods of Delegator itself, which DelegateClass
  # leaves alone when it forwards the superclass's methods, as in CRuby.
  def self.public_api # :nodoc:
    @delegator_api
  end
  @delegator_api = public_instance_methods
end

class SimpleDelegator < Delegator
  def __getobj__
    @delegate_sd_obj
  end

  def __setobj__(obj)
    @delegate_sd_obj = obj
  end
end

def DelegateClass(superclass, &block)
  klass = Class.new(Delegator)
  klass.class_eval do
    def __getobj__; @delegate_dc_obj; end
    def __setobj__(obj); @delegate_dc_obj = obj; end
  end
  klass.class_eval(&block) if block
  klass
end
