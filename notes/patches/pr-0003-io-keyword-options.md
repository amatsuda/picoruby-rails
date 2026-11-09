Branch: `io-keyword-options` (on top of mruby/mruby master ba6887491)
Opened: https://github.com/mruby/mruby/pull/7740 (2026-11-05)
Title: mruby-io: keyword options for File.new and IO.new

---

CRuby's `File.new` and `IO.new` take keyword options beside the positional mode and permission: `mode:`, `autoclose:`, `path:`, `binmode:` and so on.

```ruby
File.new(fd, autoclose: false, path: "/dev/stdout")   # fine in CRuby
File.new("log.txt", mode: "a")
```

In mruby the keywords landed in `File#initialize` as the mode argument, so the first line raised `TypeError: Hash cannot be converted to Integer`. The `logger` gem opens a File exactly that way at load time, to probe whether `path:` is supported, so `require "logger"` fails on mruby.

This change:

- `File#initialize` takes `**opts` and passes them on to `IO#initialize`. `mode:` replaces the positional mode; `path:` is the path `File#path` reports for a descriptor.
- `IO#initialize` reads `autoclose:` from its option Hash (which it already accepted and ignored) and leaves the descriptor open after `close` when it is false, as `IO#autoclose=` does. Other keywords are accepted and ignored.

Tests added to `mrbgems/mruby-io/test/file.rb` and `test/io.rb`. `rake test` passes.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
