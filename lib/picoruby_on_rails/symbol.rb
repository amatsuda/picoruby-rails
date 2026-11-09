# Symbol methods CRuby has and mruby (even with mruby-symbol-ext) lacks.
# Candidates for mruby-symbol-ext.
class Symbol
  def start_with?(*prefixes); to_s.start_with?(*prefixes); end unless method_defined?(:start_with?)
  def end_with?(*suffixes); to_s.end_with?(*suffixes); end unless method_defined?(:end_with?)
  def succ; to_s.succ.to_sym; end unless method_defined?(:succ)
  def encoding; to_s.encoding; end unless method_defined?(:encoding)
end
