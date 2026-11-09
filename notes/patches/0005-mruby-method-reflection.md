# mruby-method: public_instance_method; define_method with a Method

Status: opened upstream 2026-11-05 (mruby/mruby#7742). Shimmed by
`lib/picoruby_on_rails/method_reflection.rb`.

`ActiveSupport::Delegation.generate` calls `receiver_class.public_instance_method(method)`
to read the parameters, and `define_method(name, method_object)` elsewhere.
