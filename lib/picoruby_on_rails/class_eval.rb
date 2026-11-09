# Module#class_eval / module_eval with a String. mruby-eval implements only
# the block form ("module_eval/class_eval with string not implemented").
#
# The string is evaluated against a binding taken inside class_exec, whose
# scope is the module, so `def`, `attr_*`, `private` and `self` behave as in
# CRuby. Known gap: a constant assigned in the string is not defined on the
# module (it lands in the throwaway block scope). Candidate for mruby-eval.
class Module
  alias __por_class_eval_block class_eval

  def class_eval(*args, &block)
    return __por_class_eval_block(&block) if block
    str = args[0]
    raise ArgumentError, "wrong number of arguments (given 0, expected 1..3)" if str.nil?
    file = args[1] || "(eval)"
    line = args[2] || 1
    b = class_exec { binding }
    eval(str, b, file, line)
  end
  alias module_eval class_eval
end
