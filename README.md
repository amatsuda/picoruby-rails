# PicoRuby on Rails

A stress test for PicoRuby: load edge Ruby on Rails on the PicoRuby host binary, and turn
every wall into one of three things:

- a fix in PicoRuby (or its mruby fork / Prism compiler),
- a shim here, for CRuby stdlib and behavior PicoRuby reasonably omits,
- a fix in Rails, when Rails relies on something it should not.

`notes/findings.md` is the running log, classified that way. `notes/patches/` holds proposed
patches for submodules that are not applied here.

## Building PicoRuby for it

picoruby-on-rails runs on PicoRuby's full host build plus the gems Rails needs from it
(today `mruby-stringio`, and `mruby-file-stat`, for `File.stat`, `File.lstat` and
`File::Stat`). `build_config.rb`
loads PicoRuby's `build_config/host-full.rb` and adds them, and builds into `build/` here,
leaving the PicoRuby checkout and its `build/host` alone:

```console
bin/build-picoruby                # MRUBY_CONFIG=$PWD/build_config.rb rake -j8, in the PicoRuby checkout
bin/build-picoruby clean          # any rake arguments
```

PicoRuby links OpenSSL. On macOS with Homebrew's `openssl@3`, which is not on the compiler's
default paths, the link fails with `ld: library 'ssl' not found` unless the build is told
where it is. `bin/build-picoruby` sets the flags when `/opt/homebrew/opt/openssl@3` is there
and `LDFLAGS` and `CFLAGS` are not; for any other layout, set them:

```console
export LDFLAGS=-L/path/to/openssl/lib
export CFLAGS=-I/path/to/openssl/include
```

`bin/por` uses `build/bin/picoruby` when it is there, PicoRuby's own `bin/picoruby` when
not. `PICORUBY_ROOT` names the PicoRuby checkout and `MRUBY_FILE_STAT` the mruby-file-stat
one (default `../../ksss/mruby-file-stat` from here). mruby gems have no package registry:
a build config names each gem by a local directory, a git repository (`github:`, `git:`),
or an entry in the mgem-list index (`mgem:`), and the build compiles it in.

## Usage

```console
bin/por active_support            # require a library under PicoRuby with the shims
bin/por path/to/script.rb         # run a script
POR_TRACE=1 bin/por zeitwerk      # print every require, to locate hangs
bin/compile-survey activesupport  # compile every .rb of a framework with mrbc
bin/prails -v                     # prails: the rails command, run on PicoRuby
(cd examples/blog && ../../bin/prails db:prepare)   # its databases, once
(cd examples/blog && ../../bin/prails s)            # serve the app: http://127.0.0.1:3000/posts
(cd examples/blog && ../../bin/prails s -p 8080)    # on another port
(cd examples/blog && POR_RAISE=1 ../../bin/prails s)  # exceptions to the server log, not the 500 page
(cd examples/blog && ../../bin/prails g scaffold Comment body:text)
bin/prails new myapp --skip-bundle --skip-git        # a new app, as CRuby's rails new writes it
```

`examples/blog` is what `rails new blog --minimal --skip-bundle --skip-git` and `rails
generate scaffold Post title:string body:text` write, run on PicoRuby through
`bin/prails`, one commit per step, with `db/schema.rb` from `rails db:migrate`. `prails
db:prepare` makes its databases (`storage/*.sqlite3`, ignored by git); then `prails s` in
`examples/blog` serves its posts at http://127.0.0.1:3000/posts, and `prails test` runs
the scaffold's tests.

`bin/prails` is the `rails` command the rails gem
installs, run on PicoRuby through `bin/por`: as on CRuby, inside an app (or any directory
under one) it runs the app's own `bin/rails`, a stock binstub: Rails execs
`Gem.ruby` on it, and `Gem.ruby` is `bin/picoruby` here. Put this `bin/` on `PATH` to type
`prails server` (and `-p PORT`, `-b HOST`). The app's binstubs say `#!/usr/bin/env
picoruby`, as Rails writes them on PicoRuby: with this `bin/` first on `PATH`, running
`bin/rails` directly goes through `bin/picoruby`, which is `bin/por`. The server is WEBrick,
which runs on PicoRuby as it is (picoruby-socket's sockets are IOs, and mruby-task-thread has
the threads and groups it wants): `webrick` is in this repo's Gemfile, and `bin/por` takes the
gem from CRuby's when an app's bundle has none. The `picoruby` Rackup handler
(`lib/rackup/handler/picoruby.rb`) is rackup's WEBrick one with the defaults of `rails server`
and `POR_RAISE`, and the `puma` handler is the same, so `rails server` needs no `-u`. The data
lasts as long as the server.

Environment: `PICORUBY` (binary, default `build/bin/picoruby`, else PicoRuby's `bin/picoruby`),
`RAILS` (edge checkout), `BUNDLE_GEMFILE` (the Gemfile whose bundle is the load path; default:
the nearest `Gemfile` above the current directory whose `Gemfile.lock` names railties, else this
repo's, which names Rails from `RAILS` and propshaft). `bin/por` reads that Gemfile's lock with
PicoRuby's own `Gem.setup` (picoruby-rubygems, in PicoRuby since 326ba57d), from CRuby's gem
directories (`GEM_PATH`, which it takes from CRuby's `Gem.path`); CRuby's Bundler is not asked.
A gem bumped in Rails' gemspecs or a rebuilt Ruby still means `bundle install` on CRuby, and
`bin/por` names the gem it cannot find. The bundle is the whole
of what `rails` depends on, so gems the old hand-kept list left out are on the path now
(Active Storage, Action Mailer, Action Text, Action Cable, mail, marcel, nokogiri, ...):
`require "rails/all"` no longer skips their railties as missing, and a generated app's default
`application.rb` loads in full, Active Storage included.

`prails new APP --dev` generates an app on PicoRuby. Rails shells out for the bundle with
`"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" install`: `Gem.ruby` is `bin/picoruby`
here, and the bundler executable is `lib/picoruby_on_rails/exe/bundle`, which hands
`bundle exec rails ...` (how `--dev` re-runs the generator once Rails is in the bundle) to
Rails' executable on PicoRuby and everything else (`install`, `lock`, `binstubs`,
`exec kamal`) to CRuby's Bundler, where the gems are installed. The installers Rails runs
afterwards (`bin/rails importmap:install`, `turbo:install`, `solid_*:install`) run on
PicoRuby through `Gem.ruby`. `Gem.bin_path` for any other gem asks CRuby's RubyGems.
A stock `Gemfile` keeps `gem "puma"`, whose C extension PicoRuby cannot load: `lib/puma.rb`
stands in for it (the constants, no server), and the `puma` Rackup handler
(`lib/rackup/handler/puma.rb`) is the PicoRuby one, so the generated app runs unedited and
`rails server -u puma` serves on it. A gem that is not stubbed and stops at a native
extension is passed over by `Bundler.require` with a warning.

## Layout

- `lib/picoruby_on_rails.rb` loads the shims, each only when the build lacks the feature.
- `lib/picoruby_on_rails/*.rb` core shims (Encoding names, String#unicode_normalize,
  what picoruby-rubygems leaves to a program (`Gem.ruby`, `Gem.bin_path`, `Gem.default_dir`,
  and `Kernel#gem` taking PicoRuby's built-in libraries), Hash#merge conversion, Psych as a name for YAML, Module#ruby2_keywords,
  a Ractor stand-in, and until the mruby fixes land: Kernel#raise with a backtrace,
  Symbol#id2name, Process.setproctitle, fork keeping only the forking thread). Thread, Mutex, Queue, Monitor and ThreadGroup are mruby's own gems
  (`build_config.rb`), and Thread.each_caller_location is mruby-kernel-ext's.
- `lib/*.rb` stand-ins for gems PicoRuby cannot load or does not need (`bundler`,
  `rails-html-sanitizer`, and stubs such as `puma`, `bootsnap`, `nokogiri`, `prism`).
- `lib/picoruby_on_rails/patches/` temporary workarounds inside third-party gems, each tied to
  a pending PicoRuby/mruby fix.
