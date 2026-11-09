# mruby-class-ext: `Module#<` and friends reject singleton classes

Status: merged upstream 2026-11-05 (mruby/mruby#7737); picoruby submodule bumped to master in 5917a682
(mrbgems/picoruby-mruby/lib/mruby). Not yet upstream.

Target: hasumikin/mruby fork, `mrbgems/mruby-class-ext/src/class.c`.

```ruby
Object.new.singleton_class < Comparable   # CRuby => nil / true / false; mruby => TypeError
String.singleton_class < Class            # CRuby => true; mruby => TypeError
```

concurrent-ruby's `Synchronization::Object.safe_initialization?` is
`self.singleton_class < SafeInitialization`, so `require "concurrent"` fails.

`mod_compare_hierarchy` accepts `mrb_class_p || mrb_module_p || mrb_iclass_p` for both sides;
a singleton class is `MRB_TT_SCLASS` and fails the check even though `mrb_class_ptr` and
`is_ancestor` handle it fine.

Proposed change:

```diff
 static mrb_value
 mod_compare_hierarchy(mrb_state *mrb, mrb_value self, mrb_value other)
 {
-  if ((!mrb_class_p(self) && !mrb_module_p(self) && !mrb_iclass_p(self)) ||
-      (!mrb_class_p(other) && !mrb_module_p(other) && !mrb_iclass_p(other))) {
+  if ((!mrb_class_p(self) && !mrb_module_p(self) && !mrb_iclass_p(self) && !mrb_sclass_p(self)) ||
+      (!mrb_class_p(other) && !mrb_module_p(other) && !mrb_iclass_p(other) && !mrb_sclass_p(other))) {
     mrb_raise(mrb, E_TYPE_ERROR, "compared with non class/module");
   }
```

`mrb_sclass_p` exists in `include/mruby/value.h` (verify the exact name). The same check
appears in `mrb_mod_cmp` if it has its own copy.

Test:

```ruby
assert('Module#< with singleton classes') do
  m = Module.new
  o = Object.new
  assert_nil o.singleton_class < m
  o.extend m
  assert_true o.singleton_class < m
  assert_true String.singleton_class < Class
end
```

Shimmed meanwhile in `lib/picoruby_on_rails/module_compare.rb` (pure Ruby over `ancestors`).
