# mruby: include/prepend/extend must call append_features/prepend_features/extend_object

Status: opened upstream 2026-11-05 (mruby/mruby#7741). Shimmed by
`lib/picoruby_on_rails/module_hooks.rb` (loaded only when a probe shows append_features
is not called).

ActiveSupport::Concern overrides `append_features(base)` to extend `base` with
`ClassMethods` and run the `included` block; mruby's C `include` never called it, so a
Concern was included as a plain module: `define_callbacks`, `delegate`, `class_methods`
all missing after `include`.
