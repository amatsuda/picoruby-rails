# String#dedup, CRuby's name for String#-@ since 3.2. Sent upstream
# (mruby/mruby, string-dedup).
class String
  alias dedup -@ unless method_defined?(:dedup)
end

# String#scrub!: mruby has scrub only (sent as mruby/mruby#7782). Rails' `notes` scrubs each line of
# source it reads. Returns self; a string with nothing to replace is left
# as it is, frozen or not, as in CRuby.
class String
  unless method_defined?(:scrub!)
    def scrub!(repl = nil, &block)
      str = scrub(repl, &block)
      replace(str) unless str == self
      self
    end
  end
end
