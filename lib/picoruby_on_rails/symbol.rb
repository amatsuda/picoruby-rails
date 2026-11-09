# Symbol methods CRuby has and mruby (even with mruby-symbol-ext) lacks.
# Candidates for mruby-symbol-ext.
class Symbol
  def succ; to_s.succ.to_sym; end unless method_defined?(:succ)
  def encoding; to_s.encoding; end unless method_defined?(:encoding)
end
