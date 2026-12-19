# picoruby-rails

Run a Rails app on [PicoRuby](https://github.com/picoruby/picoruby). `prails` is the app's
`rails` command run on PicoRuby's host binary: `prails server`, `prails test`, `prails g
scaffold ...` do what `bin/rails` does, with the app's own bundle. The gem brings what CRuby
libraries need on PicoRuby and PicoRuby does not have, and does nothing when the same app runs
on CRuby.

Whatever does not run there is treated as one of three things: a fix in PicoRuby (or its mruby
fork / Prism compiler), a shim here for CRuby behavior PicoRuby reasonably omits, or a fix in
Rails, when Rails relies on something it should not. A shim goes when its fix lands.

## Installing

You need:

- a Rails app on edge Rails, 8.2.0.alpha or later: `gem "rails", github: "rails/rails",
  branch: "main"`, or a path to a checkout;
- CRuby 3.2 or later with Bundler, as always: `bundle install` runs there, and the gems it
  installs are what PicoRuby loads;
- a PicoRuby host build (`build_config/default.rb`) from master at or after 2026-12-19
  (picoruby/picoruby 3f9601ef), or the next release. Homebrew's formula builds that config:

  ```console
  brew install --HEAD picoruby
  ```

  or, from a checkout of picoruby/picoruby, `MRUBY_CONFIG=build_config/default.rb rake`, then put
  `build/host/bin` on `PATH` or set `PICORUBY`.

```ruby
# Gemfile
gem "picoruby-rails", require: false
```

```console
bundle install                        # on CRuby
bundle exec prails doctor             # the PicoRuby found, and what Rails needs of it
bundle binstubs picoruby-rails        # bin/prails
bin/prails server                     # http://127.0.0.1:3000, on PicoRuby
bin/prails test
bin/prails g scaffold Post title:string body:text
```

Run `prails` through `bundle exec` or the binstub, never bare: RubyGems' own wrapper for an
installed `prails` would activate the gem and its railties dependency before Bundler, and an
edge Rails from git or a path is no installed gem. Inside the app, or any directory under it,
Rails then runs the app's own `bin/rails`, as on CRuby.

`prails` runs the first `picoruby` on `PATH`, or the one `PICORUBY` names. The stable 4.0.5 lacks
`mruby-stringio` and `mruby-io-stat`, and a version number cannot tell the builds apart: master
has said 4.0.6 since the day 4.0.5 shipped. So `prails` probes the features themselves before
every run and stops with a message naming what is missing; `prails doctor` prints the whole list:

```console
$ bundle exec prails doctor
picoruby:  /opt/homebrew/bin/picoruby
           picoruby 4.0.6 (2026-12-19T08:02:28Z e8562cd4) RITE0400
Gemfile:   /path/to/app/Gemfile (railties 8.2.0.alpha)
rubygems (picoruby-rubygems, Gem.setup)   ok
StringIO (mruby-stringio)                 ok
...
```

Environment:

- `PICORUBY`: the binary, instead of the first on `PATH`.
- `BUNDLE_GEMFILE`: Bundler's rule, else the nearest `Gemfile` above the current directory.
- `PICORUBY_HEAP_SIZE`: default 1048576; Rails needs far more than the 6.25 MB the host tool
  builds in.
- `PICORUBY_RAILS_RAISE=1`: exceptions go to the server log instead of the 500 page.
- `PICORUBY_RAILS_TRACE=1`: print every `require`, to locate a hang.

## How it works

`prails` runs on CRuby first: Bundler finds the app's bundle (a missing Gemfile, lock, or the
gem itself each get a plain message), a PicoRuby is found and probed, a bootstrap file is
written, and PicoRuby is exec'd on it. The bootstrap puts the lock's gems on the load path
with PicoRuby's own `Gem.setup` (picoruby-rubygems), reading them from CRuby's gem directories
(`GEM_PATH`, from CRuby's `Gem.path`), where `bundle install` put them. A gem bumped in Rails'
gemspecs or a rebuilt Ruby still means `bundle install` on CRuby, and the message names the gem
it cannot find. The bundle is the whole of what `rails` depends on, so a generated app's
default `application.rb` loads in full, Active Storage included.

`Gem.ruby` is `libexec/picoruby`: PicoRuby with the shims and the bundle's load path. Rails
execs it on the app's `bin/rails`, and that directory is first on the `PATH` of everything
`prails` starts, so an app's binstubs run through it too when they say `#!/usr/bin/env
picoruby`, as Rails writes them on PicoRuby. CRuby's own `bindir` comes next on that `PATH`, so
`ruby` and `bundle` are the CRuby that ran `prails`.

The server is WEBrick, a dependency of this gem, which runs on PicoRuby as it is
(picoruby-socket's sockets are IOs, and mruby-task-thread has the threads and groups it wants).
The `picoruby` Rackup handler (`lib/rackup/handler/picoruby.rb`) is rackup's WEBrick one with the
defaults of `rails server`. A stock `Gemfile` keeps `gem "puma"`, whose C extension PicoRuby
cannot load: `lib/puma.rb` stands in for it (the constants, no server), and the `puma` Rackup
handler is the PicoRuby one, so the generated app runs unedited and `rails server` needs no
`-u`. Any other gem that stops at a native extension is passed over by `Bundler.require` with a
warning.

`prails new APP --dev` generates an app on PicoRuby. Rails shells out for the bundle with
`"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" install`: the bundler executable is
`lib/picoruby_rails/exe/bundle`, which hands `bundle exec rails ...` (how `--dev` re-runs the
generator once Rails is in the bundle) to the bundle's Rails on PicoRuby and everything else
(`install`, `lock`, `binstubs`, `exec kamal`) to CRuby's Bundler. The installers Rails runs
afterwards (`bin/rails importmap:install`, `turbo:install`, `solid_*:install`) run on PicoRuby
through `Gem.ruby`. `Gem.bin_path` for any other gem asks CRuby's RubyGems.

On CRuby the gem is inert. `require "picoruby_rails"` does nothing, and each stand-in under
`lib/` (`puma`, `bundler`, `nokogiri`, ...) starts with a `RUBY_ENGINE` guard that loads the
real file of that name from the rest of the load path instead, so `bin/rails server` there runs
the real puma, nokogiri, psych and bootsnap as before.

## Development

```console
bundle install                    # the root Gemfile: this gem, Rails from $RAILS, propshaft
bundle exec rake                  # both suites
bundle exec rake test             # the CRuby-side tests (test/*_test.rb)
bundle exec rake test:picoruby    # the PicoRuby-side tests (test/picoruby/), each through libexec/picoruby
libexec/picoruby -e 'require "active_support"'   # a library under PicoRuby with the shims and this bundle
libexec/picoruby path/to/script.rb                # a script
bin/prails new ../blog --minimal --skip-bundle --skip-git   # a new app, as CRuby's rails new writes it
```

**A PicoRuby to develop against.** `build_config.rb` here loads PicoRuby's
`build_config/default.rb` and builds it into `build/`, leaving the PicoRuby checkout's own
`build/host` alone; `bin/prails` and `libexec/picoruby` use `build/bin/picoruby` when it is
there, before anything on `PATH`:

```console
bin/build-picoruby                # MRUBY_CONFIG=$PWD/build_config.rb rake -j8, in the PicoRuby checkout
bin/build-picoruby clean          # any rake arguments
```

`PICORUBY_ROOT` names the PicoRuby checkout. PicoRuby links OpenSSL; on macOS with Homebrew's
`openssl@3`, which is off the compiler's default paths, the link fails with `ld: library 'ssl'
not found` unless the build is told where it is. `bin/build-picoruby` sets the flags when
`/opt/homebrew/opt/openssl@3` is there and `LDFLAGS` and `CFLAGS` are not; for any other
layout, set them:

```console
export LDFLAGS=-L/path/to/openssl/lib
export CFLAGS=-I/path/to/openssl/include
```

**An app to run.** In the app from `prails new` above, point the Gemfile at Rails and at this
checkout (`gem "rails", path: "/path/to/rails"` in place of the version line, and `gem
"picoruby-rails", path: "/path/to/picoruby-rails", require: false`), then:

```console
bundle install                                    # on CRuby
/path/to/picoruby-rails/bin/prails doctor
/path/to/picoruby-rails/bin/prails g scaffold Post title:string body:text
/path/to/picoruby-rails/bin/prails db:prepare
/path/to/picoruby-rails/bin/prails test
/path/to/picoruby-rails/bin/prails s              # http://127.0.0.1:3000/posts
```

or `bundle binstubs picoruby-rails` there and `bin/prails` as in Installing.

## Layout

- `exe/prails` the executable; `libexec/picoruby` what `Gem.ruby` names and what `picoruby`
  resolves to for the processes `prails` starts. Both run on CRuby through
  `lib/picoruby_rails/launcher.rb`.
- `lib/picoruby_rails/check.rb` what Rails needs from a PicoRuby, probed by the bootstrap
  before anything else and printed by `prails doctor`.
- `lib/picoruby_rails.rb` loads the shims, each only when the build lacks the feature; a
  no-op on CRuby.
- `lib/picoruby_rails/*.rb` core shims: Encoding names, String#unicode_normalize, what
  picoruby-rubygems leaves to a program (`Gem.ruby`, `Gem.bin_path`, `Gem.default_dir`, and
  `Kernel#gem` taking PicoRuby's built-in libraries), Hash#merge conversion, Psych as a name
  for YAML, Module#ruby2_keywords, a Ractor stand-in. Thread, Mutex, Queue, Monitor and
  ThreadGroup are mruby's own gems, and Thread.each_caller_location is mruby-kernel-ext's.
- `lib/*.rb` stand-ins for gems PicoRuby cannot load or does not need: `bundler`,
  `rails-html-sanitizer`, and stubs such as `puma`, `bootsnap`, `nokogiri`, `prism`. Each starts
  with the `RUBY_ENGINE` guard; `PicoRubyRails.pass_through` (`lib/picoruby_rails/pass_through.rb`)
  is what the guard calls on CRuby.
- `lib/rackup/handler/` the `picoruby` and `puma` Rackup handlers, both WEBrick.
- `lib/picoruby_rails/patches/` temporary workarounds inside third-party gems, each tied to
  a pending PicoRuby/mruby fix.
- `test/` the CRuby-side tests: the guard, the launcher, `prails doctor`. `test/picoruby/`
  the PicoRuby-side ones: threads, the mocked Bundler, RubyGems, the puma stub.
- `bin/` development tools, not in the gem: `prails`, `build-picoruby`.
