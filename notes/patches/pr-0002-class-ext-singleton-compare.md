Branch: `class-ext-singleton-compare` (on top of mruby/mruby master d47447578)
Opened: https://github.com/mruby/mruby/pull/7737 (2026-11-05) — merged as ba6887491, now in the picoruby submodule (5917a682)
Title: mruby-class-ext: compare singleton classes with Module#< and friends

---

`Module#<`, `#<=`, `#>`, `#>=` and `#<=>` from mruby-class-ext raised `TypeError: compared with non class/module` when either side was a singleton class:

```ruby
o = Object.new
m = Module.new
o.extend m
o.singleton_class < m          # CRuby => true, mruby => TypeError
String.singleton_class < Class # CRuby => true, mruby => TypeError
```

`mod_compare_hierarchy` accepted only `mrb_class_p || mrb_module_p || mrb_iclass_p`; a singleton class is `MRB_TT_SCLASS`, although `mrb_class_ptr` and `is_ancestor` walk it like any other class. The check is now a small `mod_p()` helper that also accepts `mrb_sclass_p`, used by both `mod_compare_hierarchy` and `mrb_mod_cmp`.

Test added to `mrbgems/mruby-class-ext/test/module.rb` (uses `class << o; self; end`, since the test build has no `singleton_class`). `rake test` passes.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
