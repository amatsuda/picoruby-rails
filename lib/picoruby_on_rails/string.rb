# String#dedup, CRuby's name for String#-@ since 3.2. Sent upstream
# (mruby/mruby, string-dedup).
class String
  alias dedup -@ unless method_defined?(:dedup)
end
