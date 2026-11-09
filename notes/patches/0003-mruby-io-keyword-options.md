# mruby-io: `File.new` and `IO.new` should take keyword options

Status: opened upstream 2026-11-05 (mruby/mruby#7740), branch `io-keyword-options` on
amatsuda/mruby. Shimmed meanwhile by `lib/picoruby_on_rails/file.rb`, which steps aside
once `File.new(1, autoclose: false, path: "")` works.

Target: mruby/mruby `mrbgems/mruby-io`.

CRuby:

```ruby
File.new(fd, autoclose: false, path: "/dev/stdout")   # fine
File.new("log.txt", mode: "a")
```

mruby raised `TypeError: Hash cannot be converted to Integer`: the keywords became the
`mode` positional of `File#initialize`. The `logger` gem (1.7.0, `logger/log_device.rb`,
bottom of the file) opens `File.new(f.fileno, autoclose: false, path: "")` at load time to
probe for `path:`, rescuing only `IOError`, so `require "logger"` fails and with it
`active_support/logger`.

Change: `File#initialize(fd_or_path, mode = "r", perm = 0666, **opts)` forwards `opts` to
`IO#initialize`, which already accepted a trailing Hash and ignored it; it now honors
`autoclose:`. `mode:` replaces the positional mode, `path:` sets `File#path` for a
descriptor, other keywords are ignored. Tests in `mruby-io/test/file.rb` and `io.rb`.
