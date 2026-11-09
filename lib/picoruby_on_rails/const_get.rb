# Module#const_get(name, inherit): mruby took the name alone. With inherit
# false the name is looked up in the module itself, and const_missing
# answers when it is not there. Sent upstream (mruby/mruby,
# const-get-inherit).
class Module
  alias __por_const_get_without_inherit const_get

  def const_get(name, inherit = true)
    return __por_const_get_without_inherit(name) if inherit
    mod = self
    parts = name.to_s.split("::")
    i = 0
    n = parts.size
    while i < n
      part = parts[i].to_sym
      mod = mod.const_defined?(part, false) ? mod.__por_const_get_without_inherit(part) : mod.const_missing(part)
      i += 1
    end
    mod
  end
end
