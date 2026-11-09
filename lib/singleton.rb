# Singleton. Shim: pure-Ruby stdlib not shipped with PicoRuby.
module Singleton
  def self.included(klass)
    klass.extend(ClassMethods)
  end

  module ClassMethods
    def instance
      @singleton__instance__ ||= new
    end
  end

  def clone
    raise TypeError, "can't clone instance of singleton #{self.class}"
  end

  def dup
    raise TypeError, "can't dup instance of singleton #{self.class}"
  end
end
