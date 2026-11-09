Branch: `visibility-string-names` (on top of mruby/mruby master d47447578)
Opened: https://github.com/mruby/mruby/pull/7736 (2026-11-05) — merged as a7e72ce9b, now in the picoruby submodule (5917a682)
Title: Accept String method names in public, private, protected and module_function

---

CRuby accepts a Symbol or a String for each method name given to `public`, `private`, `protected` and `module_function`:

```ruby
class A
  def x; end
  private "x"       # fine in CRuby
end
```

mruby raised `TypeError: wrong argument type String (expected Symbol)` for the String. Every other reflection method that takes a method name already coerces a String (`alias_method`, `attr_accessor`, `define_method`, `remove_method`, `undef_method`, `instance_method`, `method_defined?`), so these four were the one exception.

The change replaces `mrb_check_type(MRB_TT_SYMBOL)` + `mrb_symbol()` with `mrb_obj_to_sym()` in the per-name loops of `mrb_mod_visibility` and `mrb_mod_module_function`. `mrb_obj_to_sym` still raises TypeError for anything that is neither a Symbol nor a String. The no-argument forms are untouched.

Tests added to `test/t/module.rb` using only core methods (the test build has no mruby-metaprog). `rake test` passes.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
