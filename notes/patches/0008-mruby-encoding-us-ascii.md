# mruby-encoding: Encoding::US_ASCII

Status: opened upstream 2026-11-05 (mruby/mruby#7745). Shimmed by
`lib/picoruby_on_rails/encoding.rb`, which also answers any other encoding name as a
String (GB18030, UCS_4BE, ...): encodings are name Strings on mruby.

`active_support/inflector/transliterate.rb` lists `Encoding::US_ASCII` and
`Encoding::GB18030` at load time.
