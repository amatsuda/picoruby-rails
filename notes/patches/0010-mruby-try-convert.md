# mruby: String.try_convert, Array.try_convert, Hash.try_convert

Status: in mruby master since 2026-11-28 (d70c78312, e99ea001b, 6dcb24f0b) as a type
check only. The proposal to dispatch `to_str` / `to_ary` / `to_hash` (mruby/mruby#7886)
was declined and closed; `doc/limitations.md` now records the policy. PicoRuby's mruby
submodule (f601369b9) has the three methods, and the shim block in
`lib/picoruby_on_rails/try_convert.rb` was removed on 2026-12-06; the file keeps
the `Hash#merge` conversion below. `Array#to_ary` (identity) is a different matter
from implicit conversion, and mruby defines it since bc4972d3e (2026-12-10, in
PicoRuby's submodule ff763d28a); that shim was removed on 2026-12-13.

mruby had no `try_convert` at all; the uri gem's `URI()` calls `String.try_convert`
and rake's task arguments call `Hash.try_convert`. Both pass the type itself, so the
type-check form is enough for them.

Why mruby will not dispatch: its C code relies on one invariant, that checking an
argument's type never runs Ruby code. Functions read the receiver's length or pointer
first and check arguments afterwards (`Array#last` reads `ARY_LEN` before `mrb_as_int`
on its argument). A `to_int`, `to_str` or `to_ary` that mutates the receiver would make
the following line read freed memory. About 150 such sites exist in `src/` and
`mrbgems/`, and third-party C gems follow the same pattern. An opt-in gem cannot contain
this: once linked, every C function in the build runs under the weaker invariant. The
same reasoning will apply to any future proposal of implicit conversion.

Consequence for the one shim left in the same file: `Hash#merge` with a `to_hash`
argument stays in picoruby-on-rails. It will not be accepted upstream.

The `mrb_check_funcall()` core helper written for #7886 (respond_to? / method table /
respond_to_missing? / method_missing lookup in CRuby's order) was not taken either, as
nothing on master calls it after the type-check decision.
