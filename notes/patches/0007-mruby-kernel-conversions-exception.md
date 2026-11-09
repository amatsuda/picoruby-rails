# mruby-kernel-ext: Integer()/Float() with exception: false

Status: opened upstream 2026-11-05 (mruby/mruby#7744). Shimmed by
`lib/picoruby_on_rails/conversions.rb` (loaded only when the keyword raises).

`Integer("x", exception: false)` must answer nil; mruby raised TypeError on the Hash.
