# Symbol#capitalize, #downcase, #upcase and #casecmp in mruby-symbol-ext
# modify the String #to_s returns in place; after active_support/core_ext/
# symbol/to_s, #to_s is #name and that String is frozen, so they raise
# FrozenError. Pending mruby/mruby#7885 (notes/patches/0009); loaded only while
# the gem's own methods still break.
begin
  :a.downcase
rescue FrozenError
  class Symbol
    def capitalize = name.capitalize.to_sym
    def downcase = name.downcase.to_sym
    def upcase = name.upcase.to_sym

    def casecmp(other)
      return nil unless Symbol === other
      name.upcase <=> other.name.upcase
    end
  end
end
