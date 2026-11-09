# mruby: `public`/`private`/`protected`/`module_function` should accept String names

Status: merged upstream 2026-11-05 (mruby/mruby#7736); picoruby submodule bumped to master in 5917a682
(mrbgems/picoruby-mruby/lib/mruby). Not yet upstream.

Target: hasumikin/mruby fork used as `mrbgems/picoruby-mruby/lib/mruby` (then upstream mruby).

CRuby accepts both Symbols and Strings:

```ruby
class A; def x; end; private "x"; end        # fine in CRuby
```

mruby raises `TypeError: wrong argument type String (expected Symbol)`. Zeitwerk's
`Zeitwerk::Internal#internal` does `public "__#{name}"` at load time, so Zeitwerk cannot load.
The same C helper serves `module_function`.

Every other reflection method in mruby already coerces (`alias_method`, `attr_accessor`,
`define_method`, `remove_method`, `undef_method`, `instance_method`, `method_defined?` all
accept Strings), so this is the one outlier.

Proposed change in `src/class.c`, `mrb_mod_visibility` (the per-name loop):

```diff
     for (int i=0; i<argc; i++) {
-      mrb_check_type(mrb, argv[i], MRB_TT_SYMBOL);
-      mrb_sym mid = mrb_symbol(argv[i]);
+      mrb_sym mid = mrb_obj_to_sym(mrb, argv[i]);
       mrb_method_t m = mrb_method_search(mrb, c, mid);
```

`mrb_obj_to_sym` raises the CRuby-style TypeError for anything that is neither a Symbol nor
a String. Check whether `module_function` goes through the same loop or has its own copy of
the type check.

Test to add (test/t/class.rb or module.rb):

```ruby
assert('Module#private accepts String names') do
  c = Class.new { def x; end; private "x" }
  assert_true c.private_method_defined?(:x)
end
```

Not shimmable from Ruby: a Ruby wrapper around `private` would change which frame the no-arg
form (`private` on its own line) applies to.
