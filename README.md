# PicoRuby on Rails

A stress test for PicoRuby: load edge Ruby on Rails on the PicoRuby host binary, and turn
every wall into one of three things:

- a fix in PicoRuby (or its mruby fork / Prism compiler),
- a shim here, for CRuby stdlib and behavior PicoRuby reasonably omits,
- a fix in Rails, when Rails relies on something it should not.

`notes/findings.md` is the running log, classified that way. `notes/patches/` holds proposed
patches for submodules that are not applied here.

## Usage

```console
bin/por active_support            # require a library under PicoRuby with the shims
bin/por path/to/script.rb         # run a script
POR_TRACE=1 bin/por zeitwerk      # print every require, to locate hangs
bin/compile-survey activesupport  # compile every .rb of a framework with mrbc
bin/serve examples/blog           # serve a Rails app over HTTP: http://127.0.0.1:3000
bin/serve path/to/app 8080        # any directory with a config.ru, on another port
POR_RAISE=1 bin/serve examples/blog  # exceptions to the server log instead of the 500 page
bin/prails -v                     # prails: the rails command, run on PicoRuby
(cd examples/blog && ../../bin/prails server)       # the same app through `rails server`
(cd examples/blog && ../../bin/prails g scaffold Comment body:text)
```

`examples/blog` is a small app laid out as `rails new` would: posts you can create,
validate and delete through a form. `bin/prails` is the `rails` command the rails gem
installs, run on PicoRuby through `bin/por`: as on CRuby, inside an app (or any directory
under one) it runs the app's own `bin/rails`, a stock binstub, in the same process
(`patches/app_loader.rb`; Rails would exec a new Ruby). Put this `bin/` on `PATH` to type
`prails server` (and `-p PORT`, `-b HOST`). Running the app's `bin/rails` directly uses
CRuby. Rackup's default handler is the PicoRuby one (`lib/rackup/handler/picoruby.rb`, made the default by
`patches/rackup_handler.rb`). The host build opens only in-memory SQLite databases, so
`config/environment.rb` loads `db/schema.rb` at boot and the data lasts as long as the
server. The server (`lib/picoruby_on_rails/http_server.rb`) handles one request at a time,
one per connection.

Environment: `PICORUBY` (binary, default `picoruby/build/host/bin/picoruby` via `bin/`),
`RAILS` (edge checkout), `GEMS` (gem dir for concurrent-ruby, i18n, zeitwerk, rack, ...).

## Layout

- `lib/picoruby_on_rails.rb` loads the shims, each only when the build lacks the feature.
- `lib/picoruby_on_rails/*.rb` core shims (Thread/Mutex/Queue, Monitor, Set extras, autoload,
  Module visibility no-ops, Module#< for singleton classes, class_eval(String),
  caller_locations, Process, Hash#compare_by_identity, Symbol extras).
- `lib/*.rb` stdlib stand-ins (`securerandom` over picoruby-rng, `stringio`, `strscan`,
  `delegate`, `singleton`, `timeout`, `rbconfig`, `etc`, `tmpdir`, empty `thread`/`fiber`).
- `lib/picoruby_on_rails/patches/` temporary workarounds inside third-party gems, each tied to
  a pending PicoRuby/mruby fix.
