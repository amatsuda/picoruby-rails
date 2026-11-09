class Module
  # Visibility helpers PicoRuby lacks. These are no-ops: everything stays
  # public. Candidates for PicoRuby itself.
  def private_constant(*); end unless method_defined?(:private_constant)
  def public_constant(*); end unless method_defined?(:public_constant)
  def ruby2_keywords(*); end unless method_defined?(:ruby2_keywords)
  def private_class_method(*); end unless method_defined?(:private_class_method)
  def public_class_method(*); end unless method_defined?(:public_class_method)
  def deprecate_constant(*); end unless method_defined?(:deprecate_constant)
end

# Module#set_temporary_name (Ruby 3.3): a name for an anonymous module until
# a constant gives it one. Rails names its executor and reloader classes so.
# The name lives on the module's singleton, so other modules pay nothing.
# Candidate for mruby.
class Module
  unless method_defined?(:set_temporary_name)
    def set_temporary_name(name)
      if self.name && !singleton_class.method_defined?(:__por_temporary_name, false)
        raise RuntimeError, "can't change permanent name"
      end
      if name.nil?
        singleton_class.__send__(:remove_method, :__por_temporary_name) rescue nil
        return self
      end
      name = name.to_s
      raise ArgumentError, "empty class/module name" if name.empty?
      if /\A[A-Z]\w*(::[A-Z]\w*)*\z/.match?(name)
        raise ArgumentError, "the temporary name must not be a constant path to avoid confusion"
      end
      temp = name.dup.freeze
      singleton_class.__send__(:define_method, :__por_temporary_name) { temp }
      mod = self
      unless singleton_class.method_defined?(:__por_named, false)
        singleton_class.__send__(:define_method, :__por_named) { true }
        [:name, :to_s, :inspect].each do |m|
          orig = Module.instance_method(m)
          singleton_class.__send__(:define_method, m) do
            real = Module.instance_method(:name).bind_call(mod)
            # a permanent name, once a constant holds the module, wins
            if real.nil? && singleton_class.method_defined?(:__por_temporary_name, false)
              __por_temporary_name
            else
              orig.bind_call(mod)
            end
          end
        end
      end
      self
    end
  end
end
