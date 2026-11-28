# picoruby-regexp: `$~` is one global, not one per method scope

Status: fixed in picoruby/picoruby#598 (open). Shimmed by
`lib/picoruby_on_rails/patches/tags_base.rb`,
which loads only where a match made in a callee is still visible to the caller;
the file can go once PicoRuby's master has the fix.

`ActionView::Helpers::Tags::Base#initialize` runs `@object_name.sub!(/\[\]$/, "")`
only when the name contains `[]`, then tests `Regexp.last_match`. In CRuby that is
nil for every other name, since `$~` belongs to the method scope and nothing matched
in this one. With one global `$~`, any earlier match anywhere made every field an
indexed one ("object[] naming").

The fix is in picoruby-regexp, not in Rails. mruby keeps a slot of special
variables per Ruby scope (`MRB_SVAR_BACKREF`, `mrb_vm_svar_get/set`) and resolves
its owner as CRuby does: a C method writes through to the Ruby frame that called
it, a block to the scope it was written in. The gem publishes every match into
that slot and registers `$~` as a virtual global (`mrb_gv_define_virtual`) over it;
the compiler already reads `$1` and friends through `$~`. The methods that were
Ruby in the gem's mrblib (`sub`/`gsub` family, `scan` with a block, `start_with?`,
`slice!`, `Symbol#=~`, `Regexp.last_match`) became C on the mruby VM, since a Ruby
method cannot publish to its caller's scope. mruby/c keeps one global `$~`.

A Rails-side patch was considered and dropped: the Rails code is correct Ruby, and
the bug was PicoRuby's.
