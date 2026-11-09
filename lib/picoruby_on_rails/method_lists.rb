# The method lists with their ancestors (public_methods, private_methods,
# protected_methods, methods and the *instance_methods lists): mruby kept
# a name wherever its visibility matched along the ancestors, so a method
# a class redefined public stayed in private_methods when an ancestor had
# it private. Thor runs a command only when it is not in private_methods,
# so the public_task overrides of `rails new` were "Could not find
# command". The *_method_defined? predicates already take the nearest
# definition; the lists keep the names they confirm. Sent to mruby as
# "mruby-metaprog: the nearest definition decides a method list"
# (mruby/mruby#7774); loaded only while the build has the bug.
module PicoRubyOnRails
  module MethodLists
    # names of list that the predicate holds for on mod
    def self.select(mod, list, pred, pred2 = nil)
      result = []
      i = 0
      n = list.size
      while i < n
        name = list[i]
        if mod.__send__(pred, name) || (pred2 && mod.__send__(pred2, name))
          result << name
        end
        i += 1
      end
      result
    end

    # the class whose method table answers for obj: its singleton class
    # when it can have one
    def self.holder(obj)
      obj.singleton_class
    rescue TypeError
      obj.class
    end
  end
end

module Kernel
  alias __por_public_methods public_methods
  alias __por_private_methods private_methods
  alias __por_protected_methods protected_methods
  alias __por_methods methods

  def public_methods(all = true)
    list = __por_public_methods(all)
    return list unless all
    PicoRubyOnRails::MethodLists.select(PicoRubyOnRails::MethodLists.holder(self), list, :public_method_defined?)
  end

  def private_methods(all = true)
    list = __por_private_methods(all)
    return list unless all
    PicoRubyOnRails::MethodLists.select(PicoRubyOnRails::MethodLists.holder(self), list, :private_method_defined?)
  end

  def protected_methods(all = true)
    list = __por_protected_methods(all)
    return list unless all
    PicoRubyOnRails::MethodLists.select(PicoRubyOnRails::MethodLists.holder(self), list, :protected_method_defined?)
  end

  def methods(regular = true)
    list = __por_methods(regular)
    return list unless regular
    PicoRubyOnRails::MethodLists.select(PicoRubyOnRails::MethodLists.holder(self), list, :public_method_defined?, :protected_method_defined?)
  end
end

class Module
  alias __por_public_instance_methods public_instance_methods
  alias __por_private_instance_methods private_instance_methods
  alias __por_protected_instance_methods protected_instance_methods
  alias __por_instance_methods instance_methods

  def public_instance_methods(all = true)
    list = __por_public_instance_methods(all)
    return list unless all
    PicoRubyOnRails::MethodLists.select(self, list, :public_method_defined?)
  end

  def private_instance_methods(all = true)
    list = __por_private_instance_methods(all)
    return list unless all
    PicoRubyOnRails::MethodLists.select(self, list, :private_method_defined?)
  end

  def protected_instance_methods(all = true)
    list = __por_protected_instance_methods(all)
    return list unless all
    PicoRubyOnRails::MethodLists.select(self, list, :protected_method_defined?)
  end

  def instance_methods(all = true)
    list = __por_instance_methods(all)
    return list unless all
    PicoRubyOnRails::MethodLists.select(self, list, :public_method_defined?, :protected_method_defined?)
  end
end
