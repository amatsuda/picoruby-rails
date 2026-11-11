class Module
  # Visibility helpers PicoRuby lacks. These are no-ops: everything stays
  # public. Candidates for PicoRuby itself.
  def private_constant(*); end unless method_defined?(:private_constant)
  def public_constant(*); end unless method_defined?(:public_constant)
  def ruby2_keywords(*); end unless method_defined?(:ruby2_keywords)
  def deprecate_constant(*); end unless method_defined?(:deprecate_constant)
end
