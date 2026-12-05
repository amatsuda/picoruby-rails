# mruby-symbol-ext: Symbol#downcase & co. modify #to_s's String in place

Status: merged upstream 2026-11-28 (mruby/mruby#7885); PicoRuby's mruby submodule
(f601369b9) has it, and the shim `lib/picoruby_on_rails/patches/symbol_case.rb` was
removed on 2026-12-06. It was loaded after `active_support/core_ext/symbol/to_s` and
only while `:a.downcase` raised FrozenError there.

Active Support (rails/rails 94ca1f5b15) aliases `Symbol#to_s` to `#name`, whose
String is frozen, as Ruby 4.1's `Symbol#to_s` is. mruby-symbol-ext's `capitalize`,
`downcase`, `upcase` and `casecmp` do `to_s.downcase!` and raise
`FrozenError: can't modify frozen String`; `Post.order(title: :desc)` hit it.
The fix reads `Symbol#name`, as `#slice` already does.
