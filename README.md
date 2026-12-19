# PicoRuby on Rails

A stress test for PicoRuby: load edge Ruby on Rails on the PicoRuby host binary, and turn
every wall into one of three things:

- a fix in PicoRuby (or its mruby fork / Prism compiler),
- a shim here, for CRuby stdlib and behavior PicoRuby reasonably omits,
- a fix in Rails, when Rails relies on something it should not.

`notes/findings.md` is the running log, classified that way. `notes/patches/` holds proposed
patches for submodules that are not applied here.

It is a gem: a Rails app bundles it and runs on PicoRuby with `prails`.

## Installing

In a Rails app on edge Rails (the floor is 8.2.0.alpha; `gem "rails", github: "rails/rails",
branch: "main"`, or a path to a checkout):

```ruby
# Gemfile
gem "picoruby-on-rails", require: false
```

```console
bundle install                        # on CRuby, as always
bundle exec prails doctor             # the PicoRuby found, and what Rails needs of it
bundle binstubs picoruby-on-rails     # bin/prails
bin/prails server                     # http://127.0.0.1:3000, on PicoRuby
bin/prails test
bin/prails g scaffold Post title:string body:text
```

`prails` is the `rails` command of the app's bundle, run on PicoRuby: inside the app (or any
directory under it) Rails runs the app's own `bin/rails`, as on CRuby. Run it through `bundle
exec` or the binstub, never bare: RubyGems' own wrapper for an installed `prails` would activate
the gem and its railties dependency before Bundler, and an edge Rails from git or a path is no
installed gem. The gem is inert on
CRuby: `bin/rails server` there runs the real puma, nokogiri, psych and bootsnap as before, and
`require "picoruby_on_rails"` does nothing.

**The PicoRuby.** `prails` runs the first `picoruby` on `PATH`, or the one `PICORUBY` names, and
needs PicoRuby's host build (`build_config/default.rb`) from master at or after 2026-12-19
(picoruby/picoruby 3f9601ef), or the next release. Homebrew's formula builds exactly that
config, so until a release has it:

```console
brew install --HEAD picoruby
```

or, from a checkout of picoruby/picoruby: `MRUBY_CONFIG=build_config/default.rb rake`, then put
`build/host/bin` on `PATH` or set `PICORUBY`. The stable 4.0.5 (September) lacks `mruby-stringio`
and `mruby-io-stat`, and a version number cannot tell: master has said 4.0.6 since the day 4.0.5
shipped. So `prails` probes the features themselves before every run and stops with a plain
message naming what is missing; `prails doctor` prints the whole list:

```console
$ bundle exec prails doctor
picoruby:  /opt/homebrew/bin/picoruby
           picoruby 4.0.6 (2026-12-19T08:02:28Z e8562cd4) RITE0400
Gemfile:   /path/to/app/Gemfile (railties 8.2.0.alpha)
rubygems (picoruby-rubygems, Gem.setup)   ok
StringIO (mruby-stringio)                 ok
...
```

Environment: `PICORUBY` (the binary), `BUNDLE_GEMFILE` (Bundler's rule: else the nearest
`Gemfile` above the current directory), `PICORUBY_HEAP_SIZE` (default 1048576: Rails needs far
more than the 6.25 MB the host tool builds in), `POR_TRACE=1` (print every require, to locate
hangs), `POR_RAISE=1` (exceptions to the server log, not the 500 page).

## Building PicoRuby for development

From this checkout, `build_config.rb` loads PicoRuby's `build_config/default.rb` and builds it
into `build/` here, leaving the PicoRuby checkout and its `build/host` alone; `bin/por` and
`bin/prails` use `build/bin/picoruby` when it is there:

```console
bin/build-picoruby                # MRUBY_CONFIG=$PWD/build_config.rb rake -j8, in the PicoRuby checkout
bin/build-picoruby clean          # any rake arguments
```

`PICORUBY_ROOT` names the PicoRuby checkout. PicoRuby links OpenSSL. On macOS with Homebrew's
`openssl@3`, which is not on the compiler's default paths, the link fails with `ld: library
'ssl' not found` unless the build is told where it is. `bin/build-picoruby` sets the flags when
`/opt/homebrew/opt/openssl@3` is there and `LDFLAGS` and `CFLAGS` are not; for any other layout,
set them:

```console
export LDFLAGS=-L/path/to/openssl/lib
export CFLAGS=-I/path/to/openssl/include
```

mruby gems have no package registry: a build config names each gem by a local directory, a git
repository (`github:`, `git:`), or an entry in the mgem-list index (`mgem:`), and the build
compiles it in.

## Usage from this checkout

```console
bundle install                    # the root Gemfile: this gem, Rails from $RAILS, propshaft
bundle exec rake test             # the CRuby-side tests (test/)
bin/por active_support            # require a library under PicoRuby with the shims
bin/por path/to/script.rb         # run a script
bin/por bin/as-smoke.rb           # the smokes: bin/*-smoke.rb
bin/compile-survey activesupport  # compile every .rb of a framework with mrbc
bin/prails -v                     # prails: the rails command, run on PicoRuby
(cd examples/blog && bundle install)                 # its bundle, once (the gem by path)
(cd examples/blog && ../../bin/prails doctor)
(cd examples/blog && ../../bin/prails db:prepare)   # its databases, once
(cd examples/blog && ../../bin/prails s)            # serve the app: http://127.0.0.1:3000/posts
(cd examples/blog && ../../bin/prails s -p 8080)    # on another port
(cd examples/blog && POR_RAISE=1 ../../bin/prails s)  # exceptions to the server log, not the 500 page
(cd examples/blog && ../../bin/prails g scaffold Comment body:text)
bin/prails new myapp --skip-bundle --skip-git        # a new app, as CRuby's rails new writes it
```

`examples/blog` is what `rails new blog --minimal --skip-bundle --skip-git` and `rails
generate scaffold Post title:string body:text` write, run on PicoRuby through
`bin/prails`, one commit per step, with `db/schema.rb` from `rails db:migrate`, and the gem
in its Gemfile by path. `prails db:prepare` makes its databases (`storage/*.sqlite3`, ignored
by git); then `prails s` in `examples/blog` serves its posts at http://127.0.0.1:3000/posts,
and `prails test` runs the scaffold's tests.

The load path on PicoRuby is the lock's of the Gemfile Bundler finds: `prails` sets the bundle
up on CRuby first (so a missing Gemfile, lock, or the gem itself each get a plain message),
then PicoRuby's own `Gem.setup` (picoruby-rubygems) reads the lock from CRuby's gem
directories (`GEM_PATH`, from CRuby's `Gem.path`), where `bundle install` put the gems. A gem
bumped in Rails' gemspecs or a rebuilt Ruby still means `bundle install` on CRuby, and the
message names the gem it cannot find. The bundle is the whole of what `rails` depends on, so
`require "rails/all"` skips no railtie as missing, and a generated app's default
`application.rb` loads in full, Active Storage included.

Rails execs `Gem.ruby` on the app's `bin/rails`: `Gem.ruby` is `libexec/picoruby` here, PicoRuby
with the shims and the bundle's load path, and that directory is first on the `PATH` of
everything `prails` starts, so an app's binstubs run through it too when they say
`#!/usr/bin/env picoruby`, as Rails writes them on PicoRuby (`prails new`). CRuby's own `bindir`
comes next on that `PATH`, so `ruby` and `bundle` are the CRuby that ran `prails`. The server is
WEBrick, a dependency of this gem, which runs on PicoRuby as it is (picoruby-socket's sockets
are IOs, and mruby-task-thread has the threads and groups it wants). The `picoruby` Rackup
handler (`lib/rackup/handler/picoruby.rb`) is rackup's WEBrick one with the defaults of `rails
server` and `POR_RAISE`, and the `puma` handler is the same, so `rails server` needs no `-u`. The
data lasts as long as the server.

`prails new APP --dev` generates an app on PicoRuby. Rails shells out for the bundle with
`"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" install`: the bundler executable is
`lib/picoruby_on_rails/exe/bundle`, which hands `bundle exec rails ...` (how `--dev` re-runs the
generator once Rails is in the bundle) to the bundle's Rails on PicoRuby and everything else
(`install`, `lock`, `binstubs`, `exec kamal`) to CRuby's Bundler, where the gems are installed.
The installers Rails runs afterwards (`bin/rails importmap:install`, `turbo:install`,
`solid_*:install`) run on PicoRuby through `Gem.ruby`. `Gem.bin_path` for any other gem asks
CRuby's RubyGems. A stock `Gemfile` keeps `gem "puma"`, whose C extension PicoRuby cannot load:
`lib/puma.rb` stands in for it on PicoRuby (the constants, no server), and the `puma` Rackup
handler (`lib/rackup/handler/puma.rb`) is the PicoRuby one, so the generated app runs unedited
and `rails server -u puma` serves on it. A gem that is not stubbed and stops at a native
extension is passed over by `Bundler.require` with a warning.

## Layout

- `exe/prails` the executable; `libexec/picoruby` what `Gem.ruby` names and what `picoruby`
  resolves to for the processes `prails` starts. Both run on CRuby through
  `lib/picoruby_on_rails/launcher.rb`: Bundler finds the app's bundle, a PicoRuby is found, a
  bootstrap file is written and PicoRuby is exec'd on it.
- `lib/picoruby_on_rails/check.rb` what Rails needs from a PicoRuby, probed by the bootstrap
  before anything else and printed by `prails doctor`.
- `lib/picoruby_on_rails.rb` loads the shims, each only when the build lacks the feature; a
  no-op on CRuby.
- `lib/picoruby_on_rails/*.rb` core shims (Encoding names, String#unicode_normalize,
  what picoruby-rubygems leaves to a program (`Gem.ruby`, `Gem.bin_path`, `Gem.default_dir`,
  and `Kernel#gem` taking PicoRuby's built-in libraries), Hash#merge conversion, Psych as a name
  for YAML, Module#ruby2_keywords, a Ractor stand-in). Thread, Mutex, Queue, Monitor and
  ThreadGroup are mruby's own gems, and Thread.each_caller_location is mruby-kernel-ext's.
- `lib/*.rb` stand-ins for gems PicoRuby cannot load or does not need (`bundler`,
  `rails-html-sanitizer`, and stubs such as `puma`, `bootsnap`, `nokogiri`, `prism`). Each
  starts with a `RUBY_ENGINE` guard: on CRuby, where the app has this `lib/` on its load path
  too, `PicoRubyOnRails.pass_through` (`lib/picoruby_on_rails/pass_through.rb`) loads the real
  file of that name from the rest of the load path instead.
- `lib/picoruby_on_rails/patches/` temporary workarounds inside third-party gems, each tied to
  a pending PicoRuby/mruby fix.
- `test/` the CRuby-side tests (`bundle exec rake test`): the guard, the launcher, `prails
  doctor`. The PicoRuby side is the smokes (`bin/*-smoke.rb` through `bin/por`) and
  `examples/blog`.
- `bin/` development tools, not in the gem: `por`, `prails`, `picoruby`, `build-picoruby`,
  `compile-survey`, the smokes.
