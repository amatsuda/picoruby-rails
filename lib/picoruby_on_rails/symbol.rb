# Symbol#encoding, which CRuby has and mruby (even with mruby-symbol-ext)
# lacks. Candidate for mruby-symbol-ext.
class Symbol
  def encoding; to_s.encoding; end unless method_defined?(:encoding)
end
