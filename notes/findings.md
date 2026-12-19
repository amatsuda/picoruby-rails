# Findings: running edge ActiveSupport on PicoRuby

Each entry is classified as one of:

- **PicoRuby** — a bug or missing core feature; fix belongs in picoruby/picoruby, its mruby
  fork, or the Prism compiler (canonical home: mruby/mruby `mrbgems/mruby-compiler`).
- **shim** — CRuby stdlib or behavior PicoRuby reasonably omits; provided by this library.
- **Rails** — Rails or a dependency relies on something it should not; candidate upstream fix.

Setup: `bin/por <require-target>` runs PicoRuby with edge Rails and the gem deps on
`$LOAD_PATH` and these shims loaded. PicoRuby must be built from HEAD; the compiler binary is
`build/host/bin/mrbc` (the `bin/picorbc` symlink can point at a stale binary).

## 2026-11-05 — baseline on picoruby 4.0.6 (feae95d2), mruby 4e977f013

### Things that turned out to be fine on HEAD

A May-28 binary in `build/host/bin` produced a batch of false findings (compiler assertion on
`(...)` forwarding inside a block, `defined?` compiled as a method call, `$!` always nil,
pattern-matching bindings failing). All of these work on HEAD. Every one of the 1295 Ruby files
under `activesupport activemodel activerecord actionpack actionview activejob railties` compiles
with HEAD's `mrbc`.

### Compiler / regexp

- **PicoRuby** named captures `/(?<x>..)/` raise `RegexpError: unsupported group syntax` from
  picoruby-regexp at runtime. The compiler accepts `PM_MATCH_WRITE_NODE` but, by design (same as
  mruby's bison compiler), does not bind the captures to locals. ActiveRecord query_methods and
  the sqlite3/mysql adapters use the binding form. Two parts: regexp engine support for named
  groups, then local binding in codegen.
- **PicoRuby** `1.5r` compiles to a `Rational()` call; `Kernel#Rational` needs mruby-rational.

### Missing upstream mruby gems (build config, not code)

The host build config left out standard mruby gems that Rails' dependencies need. Added to
`build_config/default.rb` (host build only; the device gemboxes are untouched):

- mruby-class-ext — `Module#name`, `Module#<`, `class_exec`, `subclasses`, `attached_object`.
  Blocks concurrent-ruby (`self < Backend` in map.rb:129) and Zeitwerk (`Module#name`).
- mruby-enum-ext / compar-ext / range-ext / symbol-ext — `sum`, `flat_map`, `each_slice`,
  `clamp`, `Range#step`, ...
- mruby-struct, mruby-set, mruby-catch, mruby-fiber, mruby-enumerator, mruby-enum-lazy,
  mruby-rational, mruby-complex, mruby-encoding, mruby-errno, mruby-exit, mruby-process.

### Runtime gaps with no upstream gem (shimmed for now; candidates for PicoRuby/mruby)

- **PicoRuby** `Kernel#warn`, `Kernel#at_exit`, `Kernel#__dir__`, `Kernel#pp`.
- **PicoRuby** `Module#autoload` / `autoload?`. Rack and every Rails framework register nearly
  all constants with autoload. Shimmed via `const_missing` in
  `lib/picoruby_rails/autoload.rb`; the same design would work inside PicoRuby.
- **PicoRuby** `Module#private_class_method`, `public_class_method`, `private_constant`,
  `public_constant`, `ruby2_keywords`, `deprecate_constant`. Shimmed as no-ops.
- **PicoRuby** `Thread`, `Mutex`, `Monitor`, `MonitorMixin`. Shimmed as single-threaded
  no-ops; `Thread.current[]` is a plain Hash.
- **PicoRuby** `Exception#full_message`, `Hash#compare_by_identity`, `ObjectSpace::WeakMap`,
  `Object#clone(freeze:)`, `Time#strftime` (mruby-strftime exists upstream but depends on
  mruby-time, which conflicts with picoruby-time), `String#encode`/`force_encoding`
  (mruby-encoding may cover part of this; to verify).
- **PicoRuby** picoruby-require README documents `require_relative`; the mruby build does not
  define it. Shimmed using `caller`.

### stdlib shims written (pure Ruby, under `lib/`)

`thread` (empty), `fiber` (empty), `securerandom` (over picoruby-rng), `rbconfig`, `etc`,
`timeout`, `singleton`, `delegate`, `tmpdir`. Still needed by ActiveSupport: `date`, `time`,
`stringio`, `pathname`, `bigdecimal`, `openssl`, `zlib`, `strscan`, `erb`, `tempfile`,
`ipaddr`, `monitor`, `logger` (picoruby-logger exists; API parity with stdlib Logger unknown).

### Build / workspace

- After pulling picoruby, `git submodule update --init` is required: `mrbgems/mruby-compiler`,
  `mrbgems/mruby-bin-mrbc` and `mrbgems/picoruby-machine/lib/estalloc` were empty, and
  `mrbgems/picoruby-mruby/lib/mruby` was 2403 commits behind the recorded commit (no local
  commits were on it). On macOS `rake` needs
  `LDFLAGS=-L$(brew --prefix openssl@3)/lib CFLAGS=-I$(brew --prefix openssl@3)/include`.
- `bin/picorbc` is a symlink to `build/host/bin/picorbc`, which the current build does not
  produce (it produces `mrbc`), so the symlink keeps serving a stale binary.

## 2026-11-05 — fixes made in PicoRuby (uncommitted, in the picoruby working tree)

- **PicoRuby, fixed** `require`/`load` deadlock from C-entered frames. Sandbox-based `require`
  waits for a child task, but the scheduler never switches tasks while a C frame
  (`mrb_funcall`/`mrb_yield`) is on the stack (`task_across_c_boundary` in vm.c), so a
  `require` reached through `const_missing`, `inherited`, `included`, `method_added`,
  `respond_to_missing?`, `Class.new {}`, a sort block or `Array#include?`'s `==` hung forever
  at ~1% CPU. Fix: `Sandbox#run_inline` (mruby) runs the compiled file on the caller's task via
  `mrb_exec_irep`, like `eval`; `Kernel#require`/`load` use it on the mruby VM. Side effects,
  all CRuby-like: self in a required file is `main` (it was the `Object` class), `__method__`
  is nil, exceptions propagate with their backtrace. Tests in picoruby-sandbox/test.
- **PicoRuby, fixed** `$~`/`$1`/`$&` were nil inside a `sub`/`gsub` block (picoruby-regexp
  `String#__sub_each`). concurrent-ruby's `attr_atomic` camelizes with `gsub { $1.upcase }`.
- **PicoRuby, fixed** `Regexp#match`, `match?`, `=~` raised on a Symbol target, and Symbol
  had no `=~`/`match`/`match?`. ActiveSupport::Delegation does `/[^\]]=\z/.match?(method)`.

## 2026-11-05 — walls found, not yet fixed

- **PicoRuby** picoruby-regexp has no lookahead `(?=`, lookbehind `(?<=`/`(?<!`, or named
  groups `(?<name>`. ActiveSupport inflections (`/(?=a)b/`), `underscore`, `camelize` and
  many Rails regexps use them. See the survey in this file's next section.
- **mruby, fixed on the submodule branch** `public`/`private`/`protected`/`module_function`
  reject String names (notes/patches/0001). The Zeitwerk workaround is gone.
- **mruby-class-ext, fixed on the submodule branch** `Module#<` and friends raise on singleton
  classes (notes/patches/0002). `module_compare.rb` stays as a guarded fallback for older builds.
- **mruby-eval** no `class_eval`/`module_eval` with a String. Shimmed through a binding
  taken in `class_exec`; constants assigned in the string are lost.
- **mruby** no `Hash#compare_by_identity` (shimmed as a no-op flag), `Kernel#caller_locations`
  (shimmed over `caller`), `Symbol#start_with?`/`end_with?`/`succ` (shimmed),
  `Enumerable#to_set` (mruby-set lists it as unimplemented; shimmed).
- **mruby-process** cannot be added: it depends on `mruby-signal`, which picoruby's gem
  resolution does not find. `Process` is shimmed (`pid`, `clock_gettime`).

Loads cleanly now: `active_support/core_ext/object/blank`, `rack`, `zeitwerk`, `concurrent`.
`active_support` stops at the inflector's lookahead regexp.

## 2026-11-05 — regexp survey (every regexp literal in activesupport, activemodel,
## activerecord, actionpack, actionview, railties; `bin/por` is not needed, see scratch scripts)

549 distinct literals; picoruby-regexp compiles 474 and rejects 75 (80 of 623 uses):

| count | engine message | examples |
|---|---|---|
| 25 | unsupported group syntax (lookahead, lookbehind, named groups) | `(?=a)b` inflections, `^(?!$)` indent, `&(?!...)` erb/util |
| 25 | word boundaries `\b` | `(?:_|\b)html\z`, `\b(?<!\w['’`()])\p{Lower}` |
| 5 | escapes in classes: `\x..`, `[:ascii:]`, `&&` | mem_cache_store, enum.rb, redirecting.rb |
| 3 | backreferences | has_and_belongs_to_many, model_schema |
| 7 | `\h`, `\g<1>` subexpression calls, possessive `*+` | uuid.rb, generators, AR quoting |

The engine (`mrbgems/picoruby-regexp/lib/regex_engine.c`) is a Pike VM imported from an
upstream project by `lib/import.rb` ("do not edit the output by hand"); it rules out
backreferences and lookaround by design. `\b`, `\h`, `\x`, POSIX classes and named groups
(mapped to numbers) fit the design; lookaround, backreferences, `\g<>` and possessive
quantifiers do not. Where to patch depends on where the upstream lives — ask.

## 2026-11-05 — branches

- picoruby `rails-compat` (from master feae95d2): five commits, one per change above.
- mruby submodule `rails-compat` (from 4e977f013): two commits for notes/patches/0001 and 0002.
  The picoruby tree points at the submodule branch head while it is checked out; the pointer
  bump is not committed until the mruby commits land upstream.

## 2026-11-05 — regexp engine: lookaround, \b and inline options (picoruby `rails-compat`)

The engine's upstream could not be found (identifiers `ni_*`, project name scrubbed by
lib/import.rb; nothing public on GitHub or on disk), so `lib/regex_engine.c` was edited in
place; the patches need hasumikin to port them upstream.

- **PicoRuby, fixed** `(?=...)`, `(?!...)`, `(?<=...)`, `(?<!...)`: an OP_LOOK runs the body as a
  sub-match on its own scratch level; captures inside a positive body are kept. Lookbehind
  needs a bounded body (any bounded length, `(?<=a|bc)` fine). Nesting ≤ 4. Commit 98e4b8d1.
- **PicoRuby, fixed** a bare `$` or `\z` never matched (`"ab".sub(/\z/, "!")` gave `"ab"`): the
  run loop stopped as soon as no thread survived at a position. Same commit.
- **PicoRuby, fixed** `\b` / `\B` on the ASCII word class. Commit 671ae9b6.
- **PicoRuby, fixed** `(?i:...)`, `(?-mix:...)`, `(?i)`: `Regexp#to_s` interpolation
  (`/#{@acronym_regex}.../` in the inflector) produced these. Options now live per
  instruction. `Regexp.union` joins Regexps via `to_s` as CRuby does. Commit 70a27dcf.
- Survey (`bin/regexp-survey`): 579 distinct literals in the Rails frameworks, 543 compile,
  36 rejected. Remaining: named groups `(?<n>...)` (10, Active Record adapters), `\x`/POSIX
  classes/`\0`-octal in classes (6), `\h` `\p{Lower}` `\g<1>` (3 + 3 multi-line `x` ones),
  `\0\1` backreferences (2, table-name heuristics), possessive `*+` (2).
- `active_support` now loads past the inflector and stops at
  `NameError: uninitialized constant Logger::Formatter` from active_support/logger.rb:40
  (logger gem's `Logger::Formatter` not autoloaded by the shim's const_missing).

## 2026-11-05 — Active Support loads in full (picoruby `rails-compat` 8cc4ef2f)

`bin/por active_support` and `bin/por active_support/all` both print LOADED, and
`active_model` loads too. The smoke script (63 probes over the core extensions,
inflector, callbacks, cache, JSON, time, i18n, message verifier, number helper,
...) passes 63/63: scratchpad `as_smoke.rb`, to be moved under `bin/` when it settles.

### Fixed in PicoRuby (commits on `rails-compat`, newest first)

- 8cc4ef2f picoruby-regexp: `\xHH`, `\uHHHH`, `\u{...}`, `\h`/`\H` (i18n's transliterator).
- d1a65cf3 picoruby-base64: `encode64` breaks lines like CRuby, `strict_encode64`,
  `strict_decode64`, `urlsafe_encode64(padding:)`; **decode64 was broken on any
  input with newlines** (a byte outside the alphabet decoded as 0).
- 52bd6051 picoruby-time: ten-argument `Time.local`/`Time.utc` (Time#change), Rational
  seconds. Found that this mruby **checks a C function's arity from its
  `MRB_ARGS_*` declaration**: a C method declared `MRB_ARGS_ARG(1, 5)` never sees a
  seventh argument.
- 9061a6c5 build_config: `MRB_SYMBOL_MAX=0` for the host. mruby caps dynamic symbols at
  4096 and collects them; past the cap names came back as `#<Symbol>` and file names
  as `(unknown)`, which broke `require_relative` and backtraces. Worth an upstream
  look: the symbol GC seemed to reclaim symbols still referenced from irep debug info.
- 609ccccc picoruby-json: `parse(src, symbolize_names:)`, `JSON::State`,
  `pretty_generate`, `dump`, `load`, `[]`, `Fragment`, `Object#to_json`, NaN/Infinity
  rules, byte-wise string escaping (the old one was O(n²) on UTF-8).
- 2fb05b4a picoruby-regexp: class storage 2048 → 65536 words (CRuby's
  unicode_normalize tables).
- 60ecb781 picoruby-time: UTC/fixed-offset times (`Time.utc`, `Time.new(..., "+09:00")`,
  `utc`, `getutc`, `localtime`, `getlocal`, `utc?`, `utc_offset`, `zone`, `yday`,
  `dst?`, `to_a`, `Time.at(sec, usec)`, `eql?`, `hash`), `strftime` in Ruby with
  CRuby's flags, `iso8601`, `round`/`floor`/`ceil`, `day`/`month`/`nsec`/`subsec`.
- efe3eab1 picoruby-bin-picoruby: `PICORUBY_HEAP_SIZE` (KB) replaces the built-in
  6.25 MB heap; `bin/por` sets 1 GB. Out of heap showed as `NoMemoryError` with no
  backtrace.
- 484bb7ca build_config: mruby-bigint (Numeric#bytes defines 2**70).
- 01ac2f20 picoruby-regexp: named groups and `MatchData#[name]`, `Regexp#names`,
  `named_captures`, `deconstruct_keys`, `\k<name>` in replacements, `Regexp.last_match`.

Regexp survey: 556 of 579 Rails literals compile (was 543). Left: `\g<n>` subexpression
calls (not regular; 14 x-mode literals in the Postgres/SQLite adapters), `(?(1)...)`
conditionals, POSIX classes, octal escapes, backreferences, possessive quantifiers.

### Upstream mruby (mruby/mruby, from amatsuda/mruby; all `rake test` green)

- #7740 mruby-io: `File.new`/`IO.new` keyword options (`autoclose:`, `path:`, `mode:`).
  The logger gem probes `File.new(fd, autoclose: false, path: "")` at load time.
- #7741 `include`/`prepend`/`extend` call `append_features`/`prepend_features`/
  `extend_object`. **ActiveSupport::Concern did nothing on mruby** without this.
- #7742 mruby-method: `public_instance_method`, `define_method` with a Method.
- #7743 `Integer#to_s("F")` read garbage as the radix (memory-unsafe); TypeError now.
- #7744 `Integer()`/`Float()` with `exception: false`.
- #7745 `Encoding::US_ASCII`.

Shims for #7740–#7745 are in `lib/picoruby_rails/{file,module_hooks,
method_reflection,conversions,encoding}.rb`; each steps aside once the build has
the fix.

### Shims written (pure Ruby, `lib/`)

`bigdecimal` (+ `bigdecimal/util`; Rational-backed), `date` (Date, DateTime; proleptic
Gregorian, `_parse`/`strptime` for the formats Rails meets), `openssl` (Digest, HMAC,
Cipher AES-CBC/GCM, PBKDF2, KDF over picoruby-mbedtls; HMAC-SHA1 in Ruby), `digest`,
`zlib` (crc32/adler32 real, deflate raises), `psych`/`yaml` (tag tables over
picoruby-yaml's parser), `picoruby_rails/{dir,rational,weak_map,strftime,time,
unicode_normalize,rubygems,ractor,module_hooks,method_reflection,conversions,
encoding,file}`, `patches/socket` (Socket::AF_INET constants; gone since picoruby/picoruby#596, 2026-11-28). `bin/por` now puts
CRuby's own pure-Ruby stdlib directory (`RbConfig::CONFIG["rubylibdir"]`) last on
the load path, which gives erb, pathname, weakref, forwardable, unicode_normalize.

### mruby/PicoRuby gaps still shimmed (candidates for upstream)

`Dir.glob` (mruby-dir), `Rational#floor/ceil/truncate/round` (mruby-rational),
Float/Integer operators not calling `coerce` on a foreign operand, Math functions not
calling `to_f` on a Numeric, `Hash#compare_by_identity`, `ObjectSpace::WeakMap`,
`String#unicode_normalize`, `Time#zone` without the C side's `tm_zone` on non-POSIX,
`Kernel#gem` and `Gem::Version`. picoruby-logger shadows the logger gem with an
incompatible API (shim loads the gem's file instead: `PREFER_FILE`). Also found:
`Delegator` (BasicObject) needs `const_missing` → Object, as CRuby's delegate.rb has;
the shim's `autoload` now searches lexical parents by name and fires a pending autoload
when a module was reopened first (I18n::Backend).

### Compiler

`/(?<x>..)/ =~ s` still does not assign the local `x` (PM_MATCH_WRITE_NODE in
mruby-compiler's codegen.c just emits the call). Active Record's query_methods.rb and
the MySQL adapter rely on it; next compiler item.

## 2026-11-05 — Active Record: first wall is the task scheduler, not the compiler

`require "active_record"` loads, but `ActiveRecord::Base` (an autoload, so a
`const_missing` C frame is on the stack) hung at ~0 % CPU inside concurrent-ruby's
`lock_local_var.rb`, which resumes a Fiber inside `Mutex#synchronize` to probe whether
locks are per-thread. Root cause, reproduced on bare PicoRuby and then on upstream
mruby's `gctest` build: mruby-task cannot switch tasks while a Fiber is running.
`Fiber#resume` from Ruby runs the fiber under a nested `mrb_vm_exec`, and
`RETURN_IF_TASK_STOPPED` honored the pending timeslice switch inside it; the nested
exec returned nil to `fiber_switch`, and the task died silently (the process exits 0
with the task's exception as its result). The C-boundary deferral only walked the
fiber's own call-info stack, so a switch deferred by the `const_missing` frame fired
at the first instruction of the fiber. Any fiber body longer than one timeslice
(12 ms) died the same way, even at a task's top level; `Enumerator#next` is built on
Fiber. `MRB2TASK(mrb)` also computed a task pointer from a fiber's context, so
`sleep`/`Task.current`/`join` inside a fiber were memory-unsafe.

Fix sent upstream (mruby/mruby, branch `task-fiber-switch` on amatsuda/mruby):
`mrb_task_across_c_boundary()` in vm.c now answers TRUE while a fiber is current and
is shared by sleep/pass/join/Queue#pop; `mrb_task_running()` follows a fiber's
resumers back to its task (NULL on root). Semantics: a task is not preempted while
one of its fibers runs; the expired timeslice is honored once the fiber yields or
ends; `sleep` inside a fiber blocks; `Task.pass`/`join` inside a fiber raise.

Also added to the shim meanwhile: `Thread.each_caller_location` (Rails'
backtrace_cleaner.rb probes its arity at load).

## 2026-11-05 — Active Record: second wall is instance variables on String subclasses

With the fiber probe shadowed, `ActiveRecord::Base` loads up to `arel/visitors/mysql.rb`,
which builds an `Arel::Nodes::SqlLiteral < String` whose `initialize` sets `@retryable`:
mruby raised `ArgumentError: cannot set instance variable`, since only Object, Class,
Module, Hash, Data and Exception structs carry an iv slot (doc/limitations.md listed
Array). Action View's `SafeBuffer < String` sets `@html_safe` the same way, so this gates
Action Pack too. Fix sent upstream as mruby/mruby#7748: a side table in `mrb_state`
(`mrb->giv`, object pointer → iv_tbl) for the slotless types, created on first use,
marked/freed from gc.c, copied by dup/clone, frozen check kept (Range and numbers stay
frozen). No shim is possible for this; Active Record waits for the submodule to carry
#7747 (fibers) and #7748.

Found on the way and fixed in picoruby-time (rails-compat 5f8a5702): `Time.new(String)`
(Ruby 3.2 grammar, used by Active Model's `fast_string_to_time`), `Time.new(..., in:)`,
and the seventh microseconds argument of `Time.utc`/`Time.local` (used by its fallback
`new_time`). `ActiveModel::Type::DateTime/Time/Date#cast` now answer correctly. Shim
additions: `Gem.default_dir`, `Delegator.public_api` (for `DelegateClass`, used by
`ActiveRecord::Type::Time`), `Thread.each_caller_location`, and the
`concurrent/atomic/lock_local_var.rb` shadow.

## 2026-11-06 — Active Record loads in full (mruby bumped to bb3dfc7d3)

With #7747 and #7748 in the submodule (rails-compat 6cbe1fdd), `ActiveRecord::Base`,
model definition, Relation, Migration, Schema, `AbstractAdapter` and the type casts all
load; bin/ar-smoke.rb fails only on its own `adapter: "null"` (Rails has no such adapter).
Active Support smoke still 63/63. Two shim fixes on the way:

- **autoload shadowing.** The const_missing autoload cannot shadow: mruby's lexical lookup
  finds `ActiveRecord::QueryCache` (a Class, already loaded) inside
  `module ConnectionAdapters` before `ConnectionAdapters::QueryCache`'s pending autoload
  gets a chance, so `include QueryCache` raised "wrong argument type Class (expected
  Module)". The shim now fires a pending autoload once a same-named constant exists in an
  enclosing module: when the outer one is autoloaded, and at the end of the require that
  registered the inner one (not at registration: `ActiveSupport::JSON` vs Object::JSON
  would load before active_support.rb finished). Real autoload in the VM would make this
  unnecessary.
- **EncodingError** and `Encoding::CompatibilityError` & co. (named in Active Record's
  encryptor rescue lists); mruby defines none of them.

Next wall: a database. picoruby-sqlite3 is in the wasm and microcontroller builds only;
it depends on picoruby-vfs, which reopens File and Dir, so it cannot simply be added to
the host build.

## 2026-11-06 (later) — Active Record CRUD on SQLite works

bin/ar-smoke.rb now checks values: establish_connection (sqlite3, ":memory:"),
Schema.define/create_table, columns, create!, count, find, where+pluck, update!,
timestamps, order/limit, destroy, transaction rollback all pass (26/26). AS smoke 63/63.

PicoRuby (rails-compat):
- 6fb3b990 picoruby-sqlite3 builds without picoruby-vfs on a POSIX host (":memory:" only,
  SQLite3::CantOpenException); aee01403 adds it to build_config/default.rb.
- 45b5dba2 picoruby-require: LoadError#path (mruby VM only; mruby/c exceptions hold no ivars).
- edeb84b0 picoruby-regexp: extended mode. `x` used to be ignored, so every /.../x regexp in
  Rails matched its whitespace and comments literally.
- 03510d78 picoruby-regexp: \g<n> subexpression calls, recursion unrolled 8 deep
  (Rails' SQLite column_name_matcher recurses through \g<2>).

mruby upstream: #7750 Module#const_defined?("A::B"); branch define-singleton-method-body
(define_singleton_method(name, method_or_proc)); branch flat-map-to-ary (flat_map expanded
anything with #each, which split Arel::Attributes::Attribute, a Struct, into its members:
`SELECT "posts", title`).

Shim:
- (gone) patches/sqlite3.rb: the sqlite3 gem API Rails' adapter uses over picoruby-sqlite3
  (Database.new(file, options), .quote, Constants::Open, ForkSafety, encoding,
  busy_handler_timeout=, execute_batch2, Pragmas mmap_size/journal_size_limit,
  Statement#bind_params flattening, #each/#to_a). All of it is in picoruby-sqlite3 since
  picoruby/picoruby#595 (2026-11-26); execute_batch2 there returns the rows as Strings.
- Kernel#gem accepts a built-in library (it requires it).
- ObjectSpace::WeakKeyMap (strong). Exception#cause => nil (mruby has none; needs VM work).
- autoload, two more holes: (1) `module X` reopened before X's autoload fires leaves X's
  main file unloaded (ActiveRecord::Scoping's `included` never ran) — pending autoloads whose
  constant exists are now fired when each require finishes; (2) a bare `include Callbacks`
  in ActiveRecord::Base found ActiveModel::Validations::Callbacks through ancestors while
  ActiveRecord::Callbacks was still pending — include/extend/prepend swap in the lexical
  module when the call-site line names it bare. Real VM autoload would make all of this go.
- The connection pool reaper needs real threads: the smoke passes reaping_frequency: nil.
  Thread.new runs its block at once; backing it with Task is a candidate.

## 2026-11-07: upstream fixes in, shims dropped

mruby #7750 (const_defined? path), #7751 (define_singleton_method body) and
#7752 (flat_map only arrays) merged; picoruby rails-compat 72328eeb bumps
the submodule to 4f804be09. Removed const_path.rb, flat_map.rb and the
define_singleton_method shim. The Module#define_method override is now
behind a feature check: mruby-method already takes an UnboundMethod, and
upstream define_singleton_method calls Module's define_method only when it
is a C function, so a Ruby override made it fall back to the Proc-only core
one (TypeError; in AR, `remove_method(:new)` on a Post that never got it).
ar-smoke 26/26, as-smoke 63/63.

## 2026-11-07: Action Pack

bin/ap-smoke.rb: API and Base controllers through a RouteSet with Rack::MockRequest,
15/15 with values (plain, params, JSON, POST form, redirect, head, 404, url helper).
as-smoke 63/63 and ar-smoke 26/26 still.

Fixed in PicoRuby (rails-compat): picoruby-regexp possessive and nested repeats, (?#...)
comments, Onigmo group names, REGEX_MAX_GROUPS (64 on the host for uri's RFC 3986
pattern), atomic groups (as plain groups), backreferences on a backtracker (step limit
raises RegexpError), String#start_with?(Regexp).

Upstream mruby: #7758 force_encoding US-ASCII, #7759 Set#dup of an empty Set,
#7760 Module#const_get inherit + Object for a module. Opened earlier:
#7753-#7757.

Shim additions: lib/digest.rb + digest/*.rb (SHA256/SHA1 over MbedTLS, MD5 in Ruby),
lib/openssl.rb (Digest, HMAC in Ruby, AES-GCM/CBC Cipher over MbedTLS buffered to final,
PKCS5.pbkdf2_hmac, fixed_length_secure_compare); "uri" in PREFER_FILE (picoruby-uri
lacks DEFAULT_PARSER); autoload placeholders for a name already shadowed when it is
registered (handlers.rb's ERB.new against ::ERB); lib/rails-html-sanitizer.rb stub
(Nokogiri); NameError#receiver raising ArgumentError; String#encode/encode! (UTF-8,
BINARY, US-ASCII); String/Array/Hash.try_convert; Set#initialize_copy of an empty Set;
Module#const_get(name, false). bin/por adds erubi and builder.

Gotchas: HMAC#dup must copy the inner digest (MessageVerifier does hmac.dup.update);
String#sub with a String replacement eats \1 and \k<..> in patch scripts -- use the
block form.

## 2026-11-07: Action View

bin/av-smoke.rb (15/15: ERB handler, inline, FixtureResolver templates, partial
collections, locals, link_to, content_tag, tag, number/text helpers, SafeBuffer, a
controller rendering a template in a layout) and bin/av2-smoke.rb (7/7: templates from
a directory through the file system resolver, layout + content_for/yield :title,
render @items with item_counter, form_with + text_field + submit, simple_format,
button_to). CRuby runs both with the same expectations. as 63, ar 26, ap 15 still.

PicoRuby: picoruby-regexp POSIX classes ([[:alnum:]], ASCII), octal escapes (\0, \177;
\nnn with no such group), \W \D \S \H in classes; String#scan sets $~ per block call
(Erubi reads Regexp.last_match there).

Upstream mruby: #7761 IO.binread/IO.write/IO.binwrite, #7762 anonymous * and ** from
inside a block (codegen loaded register 0, self), #7763 String#dedup.

Shim: File.fnmatch (29 cases = CRuby), IO.write/binread/binwrite, Encoding.default_external/
default_internal, String#encode(!), Array#to_ary (mruby omits it on purpose),
ObjectSpace.define_finalizer (never runs), String#dedup, a tag-level
rails-html-sanitizer (safe list and full match the gem on 11 inputs; link sanitizer keeps
tags as written), patches: CaptureHelper#capture with named args (the compiler bug),
Tags::Base#initialize clears $~ first.

Known gaps: $~ is one global, not frame-local (Tags::Base relied on it; a method called
between a match and $1 clobbers it). $$ is nil (no Process). The sanitizer is not
hardened.

## 2026-11-07: SecureRandom, cookies and sessions

PicoRuby: build_config adds mruby-random (Random, Kernel#rand over floats and ranges,
Array#shuffle/sample).

Shim: Random.urandom over picoruby-rng (/dev/urandom on the host; binary String, as
SecureRandom checks length == n) and Random::Formatter#random_number/#rand (CRuby has
them in C; rejection sampling, 53-bit floats). CRuby's own securerandom.rb and
random/formatter.rb now load unchanged; the old lib/securerandom.rb shim (biased
random_number) is gone. Hash#merge/#merge!/#update convert a to_hash argument
(rack-session merges Session::Options).

bin/session-smoke.rb 7/7: ActionDispatch::Cookies + Session::CookieStore + Flash with a
KeyGenerator (PBKDF2 1000 iterations): plain, signed and encrypted (AES-256-GCM) cookies,
the session counting across requests, flash for one request, tampered signed cookie ->
nil, reset_session. Cookies set by CRuby read on PicoRuby and the other way round.

## 2026-11-07: a railties application

bin/app-smoke.rb 10/10: Rails::Application with action_controller/railtie, initialize!,
routes, a controller, the session across requests, 404. bin/app2-smoke.rb 10/10: a Blog
app in a directory (app/models, app/controllers, app/views) with active_record/railtie on
DATABASE_URL=sqlite3::memory:?reaping_frequency=0: Zeitwerk autoloads the model and
controllers, validations with I18n messages, POST -> redirect, 422, GET renders the
layout. bin/cruby runs the same scripts on CRuby; all eight smoke scripts pass on both.

PicoRuby: build_config adds mruby-process + mruby-signal (Process, $$, clock_gettime);
picoruby-regexp MatchData#[] with a Range or start, length; picoruby-yaml quoted scalars,
flow collections, ~ and :symbols (the Rails en.yml files load as Psych loads them).

Upstream mruby: #7764 Module#alias_method returns the new name (public alias_method ...).

Shim: Pathname (CRuby 4's pathname_builtin.rb loaded from a ruby checkout, its 12 C
methods in Ruby, then stdlib pathname.rb; 19 cases = CRuby); Module#set_temporary_name;
File/Dir class methods take to_path and drop encoding options; File.mtime/atime/ctime;
StringScanner rest?, bol?, scan_integer and the rest of CRuby's API; Fiber[] / Fiber[]=
storage; Kernel#system and ` over IO.popen; Exception#backtrace_locations; ENV as
CRuby's (to_h, fetch, slice, select...); Monitor cond wait_while/wait_until raise instead
of hanging; YAML load options symbolize_names/freeze; tsort on the load path.
Autoload: a placeholder also when an ancestor holds the name, and a loaded constant fires
the same name pending in its subclasses (Rails::Engine::Configuration behind
Rails::Railtie::Configuration).

Known gaps: Thread runs its block at once, so the connection pool reaper is turned off
(reaping_frequency=0) -- a Task-backed Thread is the real fix. $~ is global. The debug
exception page is not exercised.

## 2026-11-07: Thread over mruby-task

picoruby_rails/thread.rb: Thread, Mutex, ConditionVariable, Queue, SizedQueue over
mruby-task, and a reentrant Monitor/MonitorMixin (monitor.rb) as CRuby's. The main script
is itself a Task, so Thread.new starts a Task and threads interleave at sleep, blocking
pops, join and timeslice expiry, as under the GVL. Mutex is a one-token Task::Queue
(contended locks wait in the scheduler; taking the token is atomic under preemption);
Mutex and Monitor are owned by a fiber, as in CRuby >= 3.0 (each Task has its own root
Fiber). A watchdog task kills the remaining threads once the main task is DORMANT, since
mruby-task otherwise keeps running them after the script ends. Without mruby-task the
old synchronous versions load (thread_sync.rb, monitor_sync.rb).
bin/thread-smoke.rb 29/29, output identical to CRuby's. app2-smoke runs with the default
DATABASE_URL and checks the "AR Pool Reaper" thread is alive and sleeping (11/11).

Limits: a task cannot switch under a C frame (sort block, const_missing...); blocking on
another thread there raises ThreadError naming the C boundary instead of hanging.
Thread#raise raises NotImplementedError (Task has no exception injection), so Timeout
stays a no-op. Thread#kill skips ensure clauses (Task#terminate does). Task::Queue pop on
a closed empty queue with non_block returns nil; Queue raises ThreadError as CRuby.

Two walls the real Mutex exposed, both latent with the no-op one:
- concurrent-ruby took its "unsupported engine" paths: a Concurrent::Map that locks reads
  with a non-reentrant Mutex, so I18n's default procs that write to the map deadlocked.
  patches/concurrent_engine.rb makes Concurrent.on_cruby? true on mruby with Task (same
  scheduling model as the GVL); the warnings are gone too.
- mruby: a method called through an alias ran under the class holding the alias, so
  `super` re-ran the original when a subclass aliases an inherited method (Map#put is an
  alias of MriMapBackend#[]=, whose super is inside the write lock -> recursive lock).
  Also TypeError for an alias made before prepend, double calls after it. Fixed upstream
  (mruby/mruby#7765; enables mruby's skipped 'Module#prepend super in alias' test).
  patches/concurrent_map.rb was dropped once PicoRuby's submodule had it (2026-11-08), with
  the alias_method return value (#7764) and Hash#compare_by_identity (#7756) shims.

CRuby side note: app2-smoke's GET /posts is 500 under bin/cruby (Digest::SHA256 NameError
inside Rack::ETag) with or without the reaper; PicoRuby is unaffected. Not chased yet.

## 2026-11-08: a Rails app over HTTP (bin/serve)

bin/serve runs examples/blog (config.ru, config/application.rb with load_defaults 8.1,
routes file, form_with, flash, CSRF) behind a small HTTP/1.1 server over picoruby-socket's
TCPServer. List, create, validation error and delete work from curl or a browser; the
first request takes ~0.8 s, later ones 10-30 ms. What it took:

- PicoRuby (rails-compat): String#slice!(Regexp, capture) (Rack::Builder.parse_file);
  \xHH escapes from 0x80 up form a UTF-8 sequence (/\A\xEF\xBB\xBF/ matched nothing);
  picoruby-require's helpers renamed __require_* (Kernel#load called the receiver's own
  load_paths: RoutesReloader#load_paths, ArgumentError on every routes file) and ./ paths
  plus load from the working directory; picoruby-base64 decode gives binary strings (the
  masked CSRF token sliced by UTF-8 character: every form post failed authenticity);
  picoruby-time getlocal/localtime take a zone object (TimeWithZone#to_time);
  picoruby-socket: an accepted socket on macOS inherited O_NONBLOCK ("read failed" on the
  first read), and SO_REUSEPORT let a second TCPServer share a port in use silently.
- mruby #7766 (send), #7767 (binmode), #7768 (pack), opened 2026-11-08: send/__send__/public_send to method_missing lost
  keywords (Migration's DefaultStrategy -> create_table(:posts, {if_not_exists: true}));
  IO#binmode/binmode? (Rails opens its log with binmode); mruby-pack unpack a/A/Z/m/M/u
  and pack give binary strings. Shims meanwhile: send_keywords.rb, io_binmode.rb,
  unpack_binary.rb, each loaded only while the build lacks the fix.
- Shim: the autoload reverse-shadowing swap now skips a call from the holder's own file
  (`include Serialization` inside AttributeMethods' included block was swapped for
  ActiveRecord::Serialization, so default_column_serializer= was missing);
  Rails::HTML::Sanitizer.best_supported_vendor.

Not yet: file-backed
SQLite on the host build; the debug exception page; requests in parallel (a blocking read
holds the whole VM, tasks included).

## 2026-11-08: bin/rails server

`cd examples/blog && bin/rails server` boots ("=> Booting PicoRuby") and serves the app
through Thor, Rails::Command, Rails::Server and rackup. What it took:
- bin/por runs any file (bin/rails has no .rb); thor and rackup on its load path.
- Shim: Encoding#dummy? (stdlib ERB in Rack::ShowExceptions); patches/rackup_handler.rb
  makes the PicoRuby handler rackup's default (puma/falcon/webrick cannot run).
- PicoRuby: picoruby-regexp \G (ERB's scanner), and with it ^ $ as line anchors and \Z
  (all three behaved as \A / \z); picoruby-machine Kernel#trap.
- Not a PicoRuby bug: the end of boot (active_record.clear_active_connections) flushes every
  idle connection, which takes an in-memory SQLite database with it; the example loads its
  schema in config/environment.rb after initialize!, not in an after_initialize block.
Ctrl-C prints "* Stopped" and Rails' "Exiting" and exits 0: picoruby-machine catches SIGINT
while a Proc is trapped (the picoruby command had no handler: the signal killed it), and
TCPServer#accept's wait loop runs the handler (Signal.__dispatch_pending). TCPServer now listens on the host it is given
(POSIX; was INADDR_ANY): `rails server` takes 127.0.0.1 only, `-b 0.0.0.0` every interface.
That test also hit EINTR from the VM's timer tick in connect(); POSIX connect/send/recv now
go on after a signal.

## 2026-11-08: bin/rails generate scaffold

`bin/rails g scaffold Comment body:text post:references` in examples/blog
writes the same files as CRuby does from the same app (diffed; only the
migration timestamp differs). The generated controller, views and model
serve full CRUD over `bin/rails server` once the table is in db/schema.rb
(the in-memory DB does not keep migrations).

Two mruby-io gaps on the way, both still on mruby master, shimmed in
lib/picoruby_rails/file.rb (each feature-detected):
- `File.split` is missing (Rails' `migration_template`); mruby/mruby#7769.
- `IO.sysopen(path, mode, nil)` raised TypeError; CRuby takes a nil
  permission as 0666. Thor's `create_file` does
  `File.open(path, "wb", config[:perm])` with no :perm set; mruby/mruby#7770.

## 2026-11-09: mruby bumped to 1a46458b1

mruby/mruby#7766-#7770 merged; picoruby's submodule is bumped (76142e66 on
rails-compat). Removed the shims they replace: send_keywords.rb,
io_binmode.rb, unpack_binary.rb, and File.split / IO.sysopen nil perm in
file.rb. All smoke scripts, scaffold (same files as CRuby) and scaffold
CRUD over bin/rails server pass without them.

av2-smoke's button_to expectation now has action before method: Rails
87f14c57fd ("Implement button_to in terms of form_tag") changed the
attribute order, and CRuby gives the same.

`rake test:gems:picoruby` with no gem crashes every test at load with
"uninitialized constant Funicular::Store::Data"; the per-gem runs
(socket, machine, regexp, require, base64, time, yaml) pass.

## 2026-11-09: bin/rails is the rails command

The rails command moved out of examples/blog: `bin/rails` runs Rails' own
railties/exe/rails under bin/por. Rails::AppLoader finds the app's
bin/rails from the working directory up and would `exec Gem.ruby` on it;
patches/app_loader.rb loads it in this process instead. examples/blog's
bin/rails is back to the stock binstub `rails new` writes.

Walls:
- `$:` (and `$"`) did not exist; railties/exe/rails does `$:.unshift` in
  a git checkout. PicoRuby fix: picoruby-require sets them to the same
  Arrays as $LOAD_PATH / $LOADED_FEATURES (rails-compat 642b8eba). mruby
  has no global variable aliases, so a later `$LOAD_PATH = [...]` would
  part them; CRuby forbids that assignment anyway, so bin/por and the
  picotest runner (e35aebeb) now change the load path in place.
- `rails runner 'code'` stops at TOPLEVEL_BINDING (not defined). Open.

## 2026-11-09: prails, and `prails new`

bin/rails is now bin/prails. -v, help (in and out of an app), about,
server and generate work through it. Rails' own help text still says
`rails` (the USAGE files and `self.bin = "rails"` are fixed strings).

`prails new APP --skip-bundle --skip-git` walls, in order:
- Thor: `Could not find command "report_implied_options"`. **PicoRuby**
  (mruby-metaprog): private_methods kept a name an ancestor had private
  although the class redefined it public (Thor's public_task), and
  public_methods the other way round. Fix on mruby branch
  method-list-visibility (the nearest definition decides), mruby/mruby#7774; shim
  lib/picoruby_rails/method_lists.rb meanwhile.
- titleize's `/\b(?<!\w['’`()])\p{Lower}/`: picoruby-regexp had no \p{}.
  **PicoRuby** fix: character properties of the POSIX class names, ASCII
  as those classes are (rails-compat 338de7a7).
- `chmod "bin", 0755` → FileUtils.chmod_R → File.lstat: the build has no
  File.stat, File.lstat or File::Stat (nor File.mtime, File.readable?
  and friends). Open: needs a C File::Stat (mruby keeps it out of
  mruby-io; mruby-file-stat is a third-party gem).

## 2026-11-09: an app's own PicoRuby build, and `prails new` through

An application can add mrbgems without changing PicoRuby: mruby's build
reads `MRUBY_CONFIG` from anywhere. build_config.rb here loads PicoRuby's
build_config/default.rb, reopens the `host` build (`MRuby::Build.new`
with the same name adds to it) to add gems, and sets MRUBY_BUILD_DIR and
INSTALL_DIR so that the objects and the bin links land here. Without
INSTALL_DIR the install step re-points PicoRuby's own bin/ links.

mruby-file-stat declares mruby-time, which picoruby-time conflicts with;
the gem's block in build_config.rb (run after its spec) drops that
dependency, and picoruby-time's Time.at(sec, usec) serves.

`prails new newapp --skip-bundle --skip-git` then runs to the end. Against
CRuby's `rails new` from the same checkout, the trees differ only where
Rails asks the engine: the binstubs' shebang (`env picoruby`, Thor's
ruby_install_name), the Dockerfile's RUBY_VERSION (4.0), and the Gemfile's
debug/brakeman/rubocop group (only for RUBY_ENGINE "ruby"). Walls:
- File.executable?, readable?, mtime, ftype, identical? and the rest of
  FileTest: not in mruby-io. Shim lib/picoruby_rails/file_test.rb over
  File::Stat (ftype over lstat; identical? takes an IO).
- Dir::Tmpname (Tempfile): lib/tmpdir.rb now loads CRuby's tmpdir.rb
  where File::Stat exists.
- File.open(path, mode, perm: 0600): **PicoRuby** (mruby-io) twice: IO.open
  dropped the keywords (mruby/mruby#7775), and File.new
  ignored perm: (mruby/mruby#7776). Shims in file.rb.
- Pathname.new(file): File#to_path missing. Shim in file.rb; candidate for
  mruby-io.

Running the generated app is the next frontier: its boot.rb wants Bundler
and bootsnap, and rails/all brings frameworks not tried yet.

## 2026-11-09: mruby bumped to 683bcab15

mruby/mruby#7774-#7776 merged (plus Matz's 683bcab15: a nil perm: leaves
the positional permission); picoruby's submodule is bumped (rails-compat
1376b06c). Removed the shims they replace: method_lists.rb, and IO.open
keywords and File.new perm: in file.rb. All smokes, scaffold (same files
as CRuby), scaffold CRUD over prails server with Ctrl-C, and prails new
(the same 11 engine-specific differences from CRuby) pass without them.
File#to_path stayed shimmed until mruby/mruby#7777 merged; the bump to
deef377d0 (rails-compat) brought it in and the shim is gone.

## 2026-11-09: booting `prails new --minimal`

A `--minimal` app (no bootsnap in its boot.rb) boots: `bin/rails about`
prints the full report, all its railties and middleware in. Walls, in
order:
- `require "bundler/setup"` and `Bundler.require(*Rails.groups)`: a mocked
  Bundler (lib/bundler.rb). It reads the Gemfile with a small DSL and
  requires the gems of the groups asked for, passing over one whose own
  file is not on the load path (puma), as Bundler passes over a gem with
  nothing to autorequire. The load path stays bin/por's; nothing is
  resolved. Bootsnap (lib/bootsnap.rb) is no-ops, for the default app.
- Propshaft (`config.assets`) and Rake (`rails db:*`): pure Ruby, added to
  bin/por's load path.
- `paths.sort_by!.with_index { }` in Propshaft: **mruby**, Array#sort_by!
  without a block raised TypeError instead of returning an Enumerator.
  Shim lib/picoruby_rails/array.rb; sent as mruby/mruby#7778.
- Regexp.quote (Rake): **PicoRuby**, picoruby-regexp had escape only.
  Fixed on rails-compat.
- TOPLEVEL_BINDING (ERB#result, so database.yml; also `rails runner`):
  PicoRuby has Binding but not the constant. Shim
  lib/picoruby_rails/toplevel_binding.rb; candidate for PicoRuby.
- database.yml's `default: &default` and `<<: *default`: **PicoRuby**,
  picoruby-yaml had no anchors, aliases or merge keys, and flattened a
  block mapping under an anchored key. Fixed on rails-compat.
- `require "prism"` (Rails' test tasks, loaded by every rake run): a stub
  lib/prism.rb; only `rails test file:line` would need it, and raises.

`rails db:prepare` now stops at the database file: the host build of
picoruby-sqlite3 has no file VFS and opens ":memory:" only.

## 2026-11-09: the --minimal app serves a scaffold

With SQLite on ":memory:" (picoruby-sqlite3's host build has no file VFS),
`bin/rails g scaffold Post title body:text` and `bin/rails db:migrate`
(migrates, then dumps db/schema.rb, in one process) run, and
`bin/rails server` passes create, show, update, destroy and the 404
after, through the forms with CSRF; allow_browser answers an old browser
406; Ctrl-C prints "* Stopped" and "Exiting". New walls:
- useragent (allow_browser): pure Ruby, on bin/por's load path.
- Herb: load_defaults 8.2 makes it the ERB engine; a C extension. The
  patch patches/erb_implementation.rb puts Erubi back after load_defaults.

What the app itself needs for an in-memory database (each connection is a
database of its own), not shimmed:
- database.yml: `database: ":memory:"`, `max_connections: 1` and
  `idle_timeout: 0`: one connection, never reaped.
- config/environment.rb: after initialize!, load db/schema.rb and
  release the connection for the request threads.
- development.rb: `config.active_record.migration_error = false`; the
  pending-migration check opens a temporary pool, a new empty database.

Known gap: under the const_missing autoload, `defined?(Mod::Const)` is
nil and `const_defined?` false while Const's autoload is pending (CRuby:
"constant", true). mruby's defined? resolves constants in the VM without
calling const_defined?, so the shim cannot answer it; real autoload in
PicoRuby could. It hid `defined?(ActiveRecord::Schema)` here.

## 2026-11-09: rails subcommands on the --minimal app

32 subcommands run on a copy of the app, and on CRuby (bundle exec, the
same Rails checkout) on another: --version, --help, routes (-g),
initializers, middleware, stats, notes, time:zones:all, secret,
credentials:show, zeitwerk:check, boot, db:version, db:migrate:status,
db:seed, db:schema:dump, db:rollback, db:migrate, db:migrate:redo,
g model/controller/migration, destroy, test, assets:precompile and
:clobber, log:clear, tmp:clear, dev:cache, restart. 29 print the same as
CRuby (app path and timestamps aside); secret is random. Walls:
- notes: IO.readlines (**mruby**, not in mruby-io; mruby/mruby#7779),
  String#scrub! (**mruby**, mruby/mruby#7782), Prism for Ruby comments (patch: the regexp per line, as
  before Prism).
- dev:cache, restart: File.utime (**mruby**, not in mruby-io;
  mruby/mruby#7781; the shim runs touch(1)).
- time:zones:all listed 32 zones of 156: **mruby**, a read by length or in
  binary mode returned UTF-8, so tzinfo's read(8) came back 7 characters
  long. mruby/mruby#7783; shim in io_class.rb.
- mruby, found on the way: IO#gets(nil) read one line, not the rest
  (mruby/mruby#7780).
- initializers: the deprecator initializers come in another order.
  mruby-set iterates in no particular order (documented: "order may
  vary"); Rails keeps tsort's children in a Set. Both orders are valid.
- test: Warning (shim), at_exit never ran (it now does, from bin/por),
  io/wait (over IO.select), picoruby-drb's DRb in the way of the drb gem
  (dropped on first require), drb/unix without UNIX sockets (require
  answers false), bin/picoruby for `#!/usr/bin/env picoruby` subprocesses,
  rails-dom-testing (load path), Nokogiri (stub). The test env needs the
  dev setup for ":memory:" plus maintain_test_schema = false. It then
  stops at ActionController::Live: test_case.rb reopens `module Live`
  while its autoload is pending; CRuby loads it first, the
  const_missing autoload never sees `module`. With defined? (above), the
  case for autoload in PicoRuby itself.
- Fixed in the autoload shim: a require that raised still loaded the
  autoloads it had defined, and their errors hid the real one.

## 2026-11-10: mruby bumped to 5d3e05e4d

mruby/mruby#7778-#7783 merged (plus Matz's follow-ups: File.utime reads a
Time in Ruby and floors a Float; a buffer given to a read by length keeps
its encoding); picoruby's submodule is bumped (rails-compat 257e1918).
Removed the shims they replace: array.rb (sort_by!), String#scrub! in
string.rb, IO.readlines and File.utime in file.rb, and IOBinaryReads in
io_class.rb. All nine smokes pass without them, and the 32 subcommands
print what they did before: notes, time:zones:all, dev:cache and restart
the same as CRuby.

## 2026-11-10: shims the build no longer needs

A probe of the bare build (no bin/por) for each feature a shim fills
showed these native, so they are gone: file.rb (File.new keywords),
string.rb (dedup), const_get.rb, set_copy.rb, set_ext.rb (to_set),
conversions.rb, rational.rb, method_reflection.rb, module_compare.rb,
module_hooks.rb, class_eval.rb, process.rb and time.rb; IO.write /
binread / binwrite in io_class.rb, Symbol#start_with? / end_with?,
Kernel#catch, private_class_method / public_class_method, and
force_encoding("US-ASCII") and Encoding::US_ASCII in encoding.rb
(Encoding::ASCII is still missing). rational.rb and set_ext.rb were not
guarded and replaced the native methods. concurrent/atomic/lock_local_var.rb
went too: with mruby/mruby#7747 the gem's own file loads and picks
FiberLocalVar, as the shadow did. Smokes, subcommands (rails test fails as
before) and scaffold CRUD over the server are unchanged.

Still shimmed, still missing natively: among others, Symbol#succ and
#encoding, try_convert, Hash#merge with to_hash, NameError#receiver,
warn, require_relative, at_exit, __dir__, pp, private_constant,
set_temporary_name, caller_locations, Fiber[], WeakMap, Random.urandom,
ENV beyond [], String#encode, autoload, Mutex, Monitor, Dir.glob,
File.fnmatch, Pathname arguments to File, FileTest, unicode_normalize,
Kernel#system on the host. The compiler still gets anonymous * / **
inside a block wrong, so patches/capture_helper.rb stays.

## 2026-11-10: mruby-compiler2 bumped

PicoRuby's compiler (picoruby/mruby-compiler2) was synced from mruby before
mruby/mruby#7762; bumped to 9fbbf4e (mruby d912ac776, rails-compat
1a757876), so patches/capture_helper.rb is gone. Smokes and
subcommands are unchanged.

## 2026-11-10: mruby-io / mruby-dir batch

Opened mruby/mruby#7785 File.fnmatch, #7786 Dir.glob (stacked on #7785;
mruby-dir now depends on mruby-io), #7787 to_path for path arguments,
#7788 File.atime/mtime/ctime. fnmatch.rb, dir.rb, the to_path part of
file_path.rb and File.mtime in io_class.rb stand in until they merge.
CRuby 4.1 compares a [set] character with the next one under
FNM_CASEFOLD ([a] misses "A"); #7785 does not copy that.

## 2026-11-10: #7785-#7788 merged

mruby bumped to 1de7c48ec (rails-compat 13214740). fnmatch.rb,
dir.rb and io_class.rb are gone; file_path.rb keeps only what mruby still
lacks: a Pathname as a Dir.glob pattern (CRuby takes one) and the
encoding options on the File readers and writers. Smokes and subcommands
are unchanged. Aside: a PicoRuby script whose last value is an Exception
object exits 1 as if it had been raised (`RuntimeError.new("x")` alone).

## 2026-11-10: #7789-#7795 merged

mruby bumped to 02856691f (rails-compat 9694c5c2). Gone from the shims:
Symbol#succ, SystemExit#success?, Kernel#warn and #pp, NameError#receiver,
the dormant Exception#cause (native since #7757), readable?/writable?/
executable? in file_test.rb, and the to_path conversion in file_path.rb,
which now only strips encoding options (module renamed EncodingArgs).
Smokes and subcommands are unchanged. Not in this mruby yet: #7796
(String#upto stopped early, "a".upto("aa") gave ["a"]) and #7797 (a
range of symbols via String#upto; on this mruby (:"".. :a).each loops,
since #7790 merged without it).

## 2026-11-10: #7796 and #7797 merged

mruby bumped to bf76fc50b (rails-compat d22827f4), which also has Matz's
follow-up: String#upto counts by number only when both ends are all
digits ("1.9".upto("2.1") had given "001", "002"). No shim depended on
either PR, so nothing is dropped. (:"".. :a).each no longer loops; Symbol
ranges and upto match CRuby. Smokes and subcommands are unchanged.

## 2026-11-10: native autoload (mruby branch `autoload`, not yet upstream)

Module#autoload/#autoload? and Kernel#autoload in the mruby VM
(src/variable.c): a pending autoload is a sentinel stored as the constant,
so it shadows outer names the way CRuby's does; `module X`/`class X` load a
pending X first; const_defined?/defined? see it without loading;
defined?(A::B) loads A only. 24 probes match CRuby (scratchpad al.rb), plus
16 tests in mruby's test/t/autoload.rb. With the submodule checked out on the
branch, picoruby_rails/autoload.rb no longer loads (it is guarded by
`Module.method_defined?(:autoload)`), and smokes and subcommands stay green.
Two things it surfaced:
- picoruby-require loaded a file again when it was required while still
  loading (rails-compat 2ce5209c); `class Errors` in active_model/errors.rb
  reached ActiveModel's autoload for Errors and recursed.
- Date came from the shim's eager loading; CRuby gets it from time.rb, so
  require "time" now brings in date (PATCHES).
`rails test` (26) now boots and loads the tests (under the shim it died at
boot on "superclass mismatch for ActionController::Metal"), then hits a
PicoRuby bug: picoruby-machine's Signal.trap does not know mruby-signal's
signals (Signal.list has 33, Signal::LIST 4), signum raises, and its bare
`raise` is Signal.raise, which recurses into SystemStackError. Not
autoload's; next to fix. Not like CRuby: autoload? is not nil for a feature
already in $LOADED_FEATURES (core has no feature list).

## 2026-11-10: rails test passes like CRuby

On native autoload, with three PicoRuby fixes (rails-compat):
- 8ce2226b picoruby-machine: Signal.trap("INFO") (minitest's info handler)
  raised for a signal only mruby-signal lists, and the bare raise in
  Signal.signum was Signal.raise, so it recursed into SystemStackError.
- 8772d6f0 picoruby-marshal: dumps objects (o), exceptions (mesg/bt),
  marshal_dump (U), _dump (u), classes and modules (c/m) in CRuby's format;
  minitest Marshal.dumps every unexpected exception. CRuby loads what it
  dumps. No object links: a self-referring object raises ArgumentError.
- a095e0bb build_config: mruby-proc-binding, for assert_difference's
  eval(expr, block.binding).
Subcommand 26 now runs the 7 tests with CRuby's result (6 pass, the destroy
test hits the same FOREIGN KEY error). The 16 diff lines left: seed and
test order, timing, mruby's backtrace labels (`in destroy` for CRuby's
`in 'PostsController#destroy'`), and the "Running 7 tests in a single
process" line, which Rails prints only for more than one worker: the Etc
shim says 1 processor on purpose, since process parallelization needs fork
and drb/unix. Under the const_missing shim rails test still dies at boot
(superclass mismatch for ActionController::Metal), so autoload is what
unlocks it.

## 2026-11-10: autoload upstream

mruby/mruby#7798 merged (15e41abf6), with two follow-ups by matz: a
NotImplementedError naming the missing Kernel#require (PicoRuby has one), and
a flag that skips the autoload check until Module#autoload is first called.
Submodule bumped to 94a623b84 (rails-compat 2e4bea87); the const_missing
shim picoruby_rails/autoload.rb is deleted. Smokes, subcommands and
`rails test` are as on the branch.

## 2026-11-10: caller_locations upstream

mruby/mruby#7799 merged (0b67a0ac9): Kernel#caller_locations,
Exception#backtrace_locations and Thread::Backtrace::Location in
mruby-kernel-ext. Submodule bumped (rails-compat); the shim keeps only
Thread.each_caller_location, which matches CRuby's frame offsets. mruby's
caller and caller_locations take no nil length (CRuby does), so the shim
passes one only when given. The old shim could not stay: it reopened
Thread::Backtrace as a module (a class natively) and its method_defined?
guard does not see the private native caller_locations. Verify unchanged.

mruby/mruby#7802 merged (f81a6da18): caller and caller_locations take a nil
length. Submodule bumped; Thread.each_caller_location passes its length
straight through. Verify unchanged.

## 2026-11-11: named captures, to_f, coerce upstream

mruby/mruby#7803 (named captures bound to locals) and #7805 (to_f of a
Numeric where a Float is needed) merged. #7804 (coerce) was closed by matz
in favor of 9e7bbb366: the protocol costs every Integer/Float operator on a
microcontroller, so it is the opt-in gem mruby-coerce (MRB_USE_COERCE),
in full-core only. rails-compat 90db121f bumps mruby to 0fb57ce20 and
d09707ea adds mruby-coerce to the host build: 2 * 1.day and 1.5 * 1.hour
give the Durations CRuby gives. Named captures reach PicoRuby only with
picoruby/mruby-compiler2's next sync from mruby (daily workflow; its last
sync, #76, is from 0615fa725, before #7803). Verify unchanged.

## 2026-11-11: set_temporary_name, at_exit, fiber storage upstream

mruby/mruby#7806 (Module#set_temporary_name), #7807 (Kernel#at_exit) and
#7808 (Fiber[], Fiber[]=, Fiber#storage) merged; matz moved at_exit wholly
into mruby-exit (102ee568a): the blocks run as the state is closed, through
mrb_state_atexit, and a block that raises ends the process with exit().
rails-compat bumps mruby to 102ee568a. The set_temporary_name and fiber
storage shims are gone. The at_exit shim stays and now replaces the native
one: the picoruby command never closes the state (mrb_close is commented
out, "TODO: fix segv") and leaves through exit() on SystemExit, so native
blocks would never run, and bin/por runs the shim's. To drop it, the
picoruby command has to close the state on the way out, SystemExit
included. Verify unchanged; rails test runs its tests as before.

## 2026-11-12: Symbol#encoding, encoding options, FileTest upstream

mruby/mruby#7811 (Symbol#encoding, Encoding::ASCII) and #7816 (an encoding
named in a mode or in encoding:/external_encoding:, BOM|) merged. #7817
(FileTest) was closed by matz in favor of a gem: the predicates cost
~6.5 KB of text that most embedders never call, so they are mruby-io-ftype
(0f2cfd1dc, in full-core only), with the port side kept in mruby-io
(e9297ab07). rails-compat bumps mruby to 9cb462649 and adds
mruby-io-ftype to the host build. Gone: symbol.rb, file_path.rb (the
EncodingArgs that stripped encoding options), the US_ASCII/ASCII lines of
encoding.rb, and all of file_test.rb but File.birthtime, which neither
mruby-io nor the gem has. Verify unchanged.

## 2026-11-14: examples/blog generated with rails new and a scaffold

The hand-written examples/blog is replaced with what `bin/prails new blog
--minimal --skip-bundle --skip-git` and `bin/prails generate scaffold Post
title:string body:text` write, one commit per step and per follow-up. They
write what CRuby's rails new writes, but for two things Rails decides by
engine: the binstubs' shebang names `picoruby` (RbConfig's
ruby_install_name), and the Gemfile leaves out the debug group
(`RUBY_ENGINE == "ruby"` in the template). `bin/prails db:migrate` migrates
and dumps db/schema.rb.

- **Shim:** `rails new` stopped in `chmod` on bin/: FileUtils (`Entry_#entries`)
  calls `Dir.children(path, encoding: ...)`, and mruby-dir's Dir.children,
  entries, each_child and foreach take the path alone. dir.rb takes the
  option and ignores it. Candidate for mruby-dir, as #7816 was for mruby-io.
- **Gotcha:** a first-line comment with `encoding:` in it ("take encoding:,
  as ...") is a magic comment to Prism, and the file does not compile
  ("unknown or invalid encoding in the magic comment").
- **Not a bug:** `g scaffold Task` is refused as a name already taken:
  mruby-task defines ::Task.
- **App side:** development's and test's databases are `:memory:` and
  config/environment.rb loads db/schema.rb after initialize!. The checks for
  pending migrations are off, `migration_error` in development and
  `maintain_test_schema` in test: each opens a connection of its own, which
  with `:memory:` is a new, empty database, so every page (and `rails test`)
  was ActiveRecord::PendingMigrationError. CRuby would do the same with an
  in-memory database.

`prails s` in examples/blog: index, new, create, show, edit, update, destroy
all go through the scaffold's forms and redirects as on CRuby. The forms carry
no authenticity_token: edge Rails checks Sec-Fetch-Site/Origin, and a
cross-site POST is refused (422). `bin/prails test` runs the scaffold's 7
tests (11 assertions), all passing.

## 2026-11-14: CRuby's time.rb, for Time#httpdate

The scaffold's show page loads /icon.png and /icon.svg, which
ActionDispatch::Static serves with Rack::Files, and that calls
`File.mtime(path).httpdate`: NoMethodError. Time#httpdate is CRuby's
time.rb, which never loaded: `require "time"` finds picoruby-time, built
in, and answers false. patches/time.rb loads it after `require "time"`.

- **mruby compiler:** time.rb does not compile as it is. Its
  `# shareable_constant_value: literal` comment makes Prism wrap each
  constant write in a PM_SHAREABLE_CONSTANT_NODE, which codegen does not
  implement ("Not implemented: PM_SHAREABLE_CONSTANT_NODE"). The patch
  compiles it without the comment, which only matters to Ractors.
- **mruby compiler:** `break` inside `begin ... end until true` (or
  `end while false`) raises LocalJumpError: codegen compiles a do-while
  whose condition is known to end it as the body alone, with no loop for
  break, next or redo. Time.parse and Time.strptime go through make_time,
  which has such a loop, so they still raise.

Both are in mruby's mruby-compiler as in PicoRuby's mruby-compiler2.
With the patch, httpdate, rfc2822, xmlschema, iso8601, Time.httpdate,
Time.rfc2822 and Time.iso8601 answer as CRuby's do; the icons and the
stylesheet are served, and a conditional GET is 304.

## 2026-11-15: Warning, arity, compiler fixes upstream

mruby/mruby#7821 (mruby-warning; Kernel#warn drops a warning whose category
is off and goes through Warning.warn), #7822 (Proc#arity and Method#arity
count keyword parameters), #7823 (break, next and redo in `begin ... end
until true`) and #7824 (constants under shareable_constant_value) merged.
rails-compat bumps mruby to 7ab828c1d, adds mruby-warning to the host
build, and bumps mrbgems/mruby-compiler to picoruby/mruby-compiler2#77
(fc353068a, the sync from mruby 67cbe80401df), which brings #7803: named
captures now bind locals on PicoRuby. warning.rb is gone.

#7823 and #7824 are in mruby's mruby-compiler only: mruby-compiler2's last
sync predates them, so patches/time.rb still strips the magic comment, and
Time.parse still raises LocalJumpError, until the next sync and its bump.
Smokes as before; examples/blog's tests pass. The subcommand list (scratchpad
sub/run.sh), run on a copy of examples/blog, exits 0 for each command but
`test`, which fails on what the list's own generators add: `g job` writes a
job test for an app without Active Job, and `g model Comment
post:references` a fixture whose post the scaffold's destroy test cannot
delete (FOREIGN KEY). CRuby would fail the same.

## 2026-11-16: Random::Formatter, urandom and Dir encoding: upstream

mruby/mruby#7827 (Kernel#warn passes category: by Warning.warn's arity),
#7828 (Dir.new, entries, children and the rest take encoding:), #7829
(Random::Formatter) and #7830 (mruby-random-urandom: Random.urandom over a
new mrb_hal_urandom(), /dev/urandom on posix) merged. Matz then moved
Random::Formatter out of mruby-random into the opt-in gem
mruby-random-formatter (0cf1f7b57: 3.9 KB of text in every default build),
so it goes the way of mruby-coerce.

rails-compat bumps mruby to 0e19863ff and adds mruby-random-formatter and
mruby-random-urandom to the host build. The random.rb and dir.rb shims are
gone: CRuby's securerandom.rb and random/formatter.rb load unchanged over the
native ones, and FileUtils' chmod_R and rm_r pass encoding: to Dir.children
natively. The smokes give the same counts as before.

## 2026-11-16: TOPLEVEL_BINDING and String#encode: upstream

mruby/mruby#7831 (TOPLEVEL_BINDING in mruby-binding: self main, private
`def`, locals that `eval` adds kept across calls, the main script's own
locals not shared) and #7832 (the opt-in gem mruby-encoding-transcode:
String#encode and #encode! between UTF-8, ASCII-8BIT and US-ASCII with
CRuby's options and messages, EncodingError and the Encoding:: errors, and
Encoding.default_external/default_internal) merged.

rails-compat bumps mruby to fd52343e9 and adds mruby-encoding-transcode to
the host build. toplevel_binding.rb is gone, and encoding.rb keeps only the
encoding-name constants and the String-as-Encoding methods (name,
ascii_compatible?, dummy?). Unlike the shim, Encoding.default_external=
takes only the names mruby-encoding knows. Smokes as before; examples/blog's
tests pass.

## 2026-11-16: private_constant, public_constant, deprecate_constant: upstream

mruby/mruby#7833 merged: Module#private_constant, #public_constant and
#deprecate_constant in core. A constant path (`Foo::X`, `self::X`) to a
private constant raises CRuby's NameError or calls const_missing,
`defined?` and `constants` leave it out, and lexical reads and const_get
still see it. Reading a deprecated constant warns through mruby-warning
when Warning[:deprecated] is true; a follow-up upstream (3a118cbfe) keeps
deprecated constants out of the constant cache, so every read warns.

rails-compat bumps mruby to 3a118cbfe. module.rb keeps only the
ruby2_keywords no-op; concurrent-ruby's private_constant calls now really
hide those constants. Smokes as before; examples/blog's tests pass.

## 2026-11-18: ObjectSpace::WeakMap and WeakKeyMap: upstream

mruby/mruby#7837 merged: the opt-in gem mruby-objectspace-weakmap, with
ObjectSpace::WeakMap (keys and values held weakly, keys by identity) and
ObjectSpace::WeakKeyMap (keys held weakly, by eql? and hash; values held
as long as their keys), on weak tables in the GC. A follow-up upstream
(961fb6192) builds the weak tables only when the gem is in the build
(MRB_USE_GC_WEAK). Testing it under AddressSanitizer turned up a
use-after-free in Array#delete_at, fixed in #7836.

rails-compat bumps mruby to 961fb6192 and adds mruby-objectspace-weakmap
to the host build. The WeakMap and WeakKeyMap shims are gone, so their
entries are now really collected; weak_map.rb is now finalizer.rb, with
only the define_finalizer stub.

## 2026-11-18: ObjectSpace.define_finalizer, defined? in a BasicObject: upstream

mruby/mruby#7839 merged: the opt-in gem mruby-objectspace-finalizer, with
ObjectSpace.define_finalizer and undefine_finalizer on the GC's weak tables.
The GC cannot run Ruby code, so the finalizers of a collected object run at
the next define_finalizer, after GC.start, or at exit. #7840 makes
mruby-exit run the state's remaining exit hooks, the finalizers among them,
when an at_exit block calls exit or raises. #7838 moves the helpers
`defined?` compiles to from Kernel to BasicObject, so `defined?(@x)` in a
BasicObject subclass no longer goes to method_missing.

rails-compat bumps mruby to a34755960 and adds mruby-objectspace-finalizer
to the host build. finalizer.rb is gone, so Action View's finalizers for
inline templates now really run. The picoruby command never calls
mrb_close() (commented out with "TODO: fix segv" in picoruby.c), so neither
at_exit blocks nor the finalizers left to the exit run there.

lib/delegate.rb is now CRuby's own delegate.rb (0.7.0, from Ruby
4.1.0dev e6e232d5fa), unchanged, in place of the method_missing shim.
SimpleDelegator#__getobj__ asks `defined?(@delegate_sd_obj)`, which
recursed through Delegator#method_missing before #7838; it needs only
the ruby2_keywords no-op from module.rb. A probe of SimpleDelegator,
DelegateClass, ==, eql?, respond_to?, dup and method answers as CRuby.

## 2026-11-18: CRuby's time.rb loads as it is

rails-compat bumps mrbgems/mruby-compiler to 1ba6f03 (the sync of mruby
0e19863ffaf0), which compiles constants under `# shareable_constant_value`
(mruby c54a30894) and a `break` in a `begin ... end until true` (mruby
0e3171609). CRuby's time.rb then compiles unchanged, so patches/time.rb,
which evaluated it with the magic comment stripped, is gone: "time" is in
PREFER_FILE, and `require "time"` takes the file over picoruby-time.
Time.parse and Time.strptime, which raised LocalJumpError before, answer
as CRuby's.

## 2026-11-18: at_exit is mruby-exit's

The picoruby command closes the state at exit now (rails-compat
d9d9f004): it never called mrb_close(), which segfaulted because main()
freed the program's irep with mrc_irep_free() while an at_exit block made
from it was alive, and cleanup() freed the argument buffers after the
close. A SystemExit is no longer turned into exit() at once either, so
mruby-exit's at_exit blocks run as the state is closed, with `$!` set, as
do the finalizers of the objects still alive. Kernel#at_exit in kernel.rb,
PicoRubyRails.run_at_exit and bin/por's begin/rescue that called it are
gone. minitest runs the tests from its at_exit block as before, and a
failing test or an uncaught exception still exits 1.

## 2026-11-18: ENV is picoruby-env's

picoruby-env has the rest of CRuby's ENV API now (rails-compat
2aec5922): Enumerable, fetch, key?, to_h, update, select and
the others env.rb added, in while loops that run on mruby/c too. env.rb
is gone. mruby-env was not an option: picoruby-env is a dependency of
eight PicoRuby gems (shell, dir, time, vfs and others), and both define
ENV.

## 2026-11-29: $~ belongs to the method scope

picoruby/picoruby#598 (merged, 377b53f8): on the mruby VM $~ lives in
mruby's per-scope special-variable slot, as in CRuby. A match in a callee
stays there, a method starts with $~ nil, a block shares the scope it was
written in. Tags::Base#initialize reads Regexp.last_match after a
conditional sub! and now gets nil for a plain name, as Rails expects. The
tags_base shim, which cleared $~ first, is gone (notes/patches/0011).

The block forms of sub/gsub/scan are Ruby loops the C method runs on its
own frame (mrb_exec_irep with a scope-less proc), so a block there runs
with no C frame between it and the task: Task.pass and sleep work inside,
which they did not in the first version of the PR, where the block was
yielded from C.

## 2026-12-03: Module#const_source_location, and require through a symlink

Zeitwerk 2.8.3 (cref.rb:72) asks `Module#const_source_location` where an
already-defined constant came from, for a log line. mruby has no such
method and records no constant locations. Shimmed in module.rb: `[]` for a
defined constant (CRuby's answer for a constant defined in C), nil
otherwise. Proposed for mruby-metaprog with the same semantics.

Next wall, a PicoRuby one: solid_cache's `loader.ignore("#{__dir__}/generators")`
never matches, so Zeitwerk eager-loads `lib/generators` and dies on
`Rails::Generators`. Bundler puts solid_cache on the load path through
`~/.rbenv/.../gems/solid_cache-1.0.10`, a symlink to
`~/.gem/rbenv_shared/solid_cache-1.0.10`. CRuby's `require` runs a file
under its realpath, so `__FILE__`, `caller_locations` and `__dir__` all
say `.gem/rbenv_shared`. picoruby-require runs it under the path it was
found by (`__FILE__` and the caller path say `.rbenv/...`), while PicoRuby's
`__dir__` does resolve the realpath: the two disagree, and Zeitwerk's root
dir (from `caller_locations`) and its ignore list (from `__dir__`) name
different strings. Fix belongs in picoruby-require: realpath the found
file before loading it, as CRuby does.

## 2026-12-03: rails/all loads, a default app boots

With picoruby #601, #602 and #603 in master, the compiler pin past
mruby #7911, and two more PicoRuby fixes still as PRs, `require "rails/all"`
loads and a generated app with Active Storage boots (`rails runner`), then
exits.

- marcel's tables spell `\u0000` inside `n` patterns: CRuby takes a `\u`
  below 0x80 in a binary regexp; picoruby-regexp refused every `\u` under
  `n`. Fixed in picoruby-regexp (branch picoruby-regexp-unicode-escape-under-n).
- mail's generated address parser is one array literal of 200,000 Integers,
  past mruby's `MRB_ARY_LENGTH_MAX` of 131072 ("array size too big"). The
  host build has no reason for the cap: `MRB_ARY_LENGTH_MAX=0`, proposed for
  PicoRuby's host-full.rb and set in build_config.rb here meanwhile. Note:
  mruby's rake does not recompile array.c when a -D flag changes; a clean
  build was needed.
- `rails runner` then printed and never exited: Active Record's connection
  reaper thread was created but never ran before the script ended, the
  Thread shim registered a thread only when its task first ran, and the
  watchdog's kill pass at main's end missed it. Fixed in the shim.

## 2026-12-04: all of it in PicoRuby master

picoruby #605 (`\u` below 0x80 under `n`) and #606 (`MRB_ARY_LENGTH_MAX=0`
in host-full.rb) merged, as did mruby #7914 (Module#const_source_location).
por's PicoRuby is built from PicoRuby master again (clean build, 4caaabd6),
and build_config.rb no longer sets the array cap itself. The
const_source_location shim stays until PicoRuby's mruby pin moves past
mruby #7914. On this build: the nine smokes pass, and the generated app
with Active Storage boots under `rails runner` and serves `/up` and `/`.

## 2026-12-04: `prails new APP --dev` runs on PicoRuby

`rails new` aborted at `bundle install`: Rails shells out with
`"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" install`, and the
RubyGems shim had no `bin_path` and a bare "picoruby" for `Gem.ruby`.

- `Gem.ruby` is `bin/picoruby` (bin/por), `Gem.bin_path("bundler", "bundle")`
  is `lib/picoruby_rails/exe/bundle`, a Ruby file that hands
  `bundle exec rails ...` to Rails' executable on PicoRuby (how `--dev`
  re-runs the generator once Rails is bundled) and everything else to
  CRuby's Bundler; any other gem's `bin_path` is asked of CRuby's RubyGems.
  The installers Rails runs afterwards (`bin/rails importmap:install`, ...)
  run on PicoRuby through `Gem.ruby`. Generated tree = CRuby's, but for the
  development group Rails gates on `RUBY_ENGINE == "ruby"`, the `picoruby`
  shebang, and `RUBY_VERSION=4.1` (mruby's version.h is two-segment).
- A program `exec`ed from PicoRuby is killed by SIGALRM (exit 142) once it
  has run for a tick: mruby-task's POSIX port drives the tick with
  `setitimer`, and an interval timer survives execve. Fixed in mruby-task
  (ticker thread, branch task-tick-thread); the stub uses `system` until
  the fix is in PicoRuby's mruby pin. PicoRuby's own hal.c `setitimer` is
  not live on mruby builds.
- A stock Gemfile has `gem "puma"`, whose `puma_http11` is a C extension:
  every `bin/rails` of the new app died at boot in Bundler.require. The
  mocked Bundler now passes over a gem whose load stops at a feature the
  bundle has only as `.bundle`/`.so`, with a warning; a missing Ruby file
  is still the gem's error. hoge had puma commented out by hand.
- thor prints "insert" where CRuby prints "append": `flag == /\z/`;
  picoruby-regexp had no `Regexp#==` (picoruby #608).
- puma stubbed (`lib/puma.rb`: the constants, no server) and the `puma`
  Rackup handler made the PicoRuby one (`lib/rackup/handler/puma.rb`), so
  a generated app runs unedited and without a warning, and `rails server
  -u puma` serves on it. The pass-over rule above stays for any other gem
  that stops at a native extension. `prails new --dev`: 0 warnings, tree
  as before.

## 2026-12-05: WEBrick on PicoRuby (spike)

- The pinned mruby carries mruby-task-thread (Thread, Mutex,
  ConditionVariable, Queue, SizedQueue) and mruby-task-monitor; neither is
  in `build_config.rb` yet, so the Thread/Monitor shims still load. A
  scratch build with both: Thread.new/join, Thread#[], join(timeout),
  Thread#raise all work, and a thread-per-connection server over
  picoruby-socket's `TCPServer#accept` served 4 concurrent 1-second
  requests in 1.09 s wall (accept and gets poll with `sleep_ms 10`, so
  they yield to the other tasks).
- `require "webrick"` loads completely after two shims: `lib/io/nonblock.rb`
  (a C extension in CRuby; WEBrick asks `respond_to?(:nonblock=)` first)
  and `RUBY_RELEASE_DATE` (PicoRuby defines RUBY_VERSION and
  RUBY_DESCRIPTION but not this one; WEBrick's Server header reads it).
- Wall, in picoruby-socket: TCPServer and TCPSocket are `BasicSocket <
  Object`, not IO. WEBrick's loop is `IO.select([shutdown_pipe,
  *listeners])`, `svr.to_io.accept_nonblock(exception: false)` and
  `sock.to_io.wait_readable`; mruby-io's `IO.select` takes IO data only
  (`io_get_open_fptr`, no `to_io` as CRuby does), and the sockets have no
  `fileno`, `to_io` or `addr`. Also missing on the way: `Socket.tcp_server_sockets`,
  `TCPServer.for_fd`, `accept_nonblock(exception: false)`,
  `IO#read_nonblock(len, buf, exception: false)` (mruby-io takes 1..2
  arguments), `ThreadGroup` (mruby-task-thread), `local_address` (nil).
  Fix at source: the posix port of picoruby-socket as IO subclasses
  (BasicSocket under IO where the port has file descriptors), or at least
  `fileno`/`to_io` plus `IO.select` resolving `to_io`; ThreadGroup in
  mruby-task-thread. Nothing in por can bridge a non-IO socket into
  `IO.select`.

## 2026-12-06: Thread and Monitor from mruby's gems; shim audit

- `build_config.rb` now builds mruby-task-thread and mruby-task-monitor
  (gemdir under picoruby-mruby/lib/mruby/mrbgems, as host-full.rb does for
  the other mruby gems). `lib/picoruby_rails/thread.rb` and `monitor.rb`
  are gone; `lib/thread.rb` and `lib/monitor.rb` stay as empty requires.
  bin/thread-smoke.rb 29/29 with output identical to CRuby's; as-smoke
  63/63, app-smoke 10/10, app2-smoke 11/11 (the AR pool reaper thread is
  alive and sleeping), session 7/7, bundler 4/4, rubygems 9/9; examples/blog
  serves /up, /posts and a POST, and `prails test` 7 runs, 0 failures.
- Audit of the other shims against the pinned mruby (f601369b9):
  - `patches/symbol_case.rb`: mruby-symbol-ext reads `Symbol#name` now
    (mruby/mruby#7885 is in the pin); the guard never fired. Removed.
  - `try_convert.rb`: `String/Array/Hash.try_convert` are in the pin
    (d70c78312); the guarded block removed. `Array#to_ary` and the
    `Hash#merge` conversion stay (mruby will not do them, notes/patches/0010).
  - `lib/timeout.rb` stays: CRuby's timeout.rb would run over
    mruby-task-thread (watcher thread, Thread#raise) but calls
    `watcher.group.enclosed?` and `ThreadGroup::Default.add`, and
    mruby-task-thread has no ThreadGroup (`Thread#group` is nil). ThreadGroup
    upstream unblocks both this and WEBrick.
  - `module.rb`'s `Module#const_source_location`: merged in mruby as
    mruby/mruby#7914 (fbea5159c, 2026-12-04), one day after the pin
    (f601369b9, 2026-12-03). Its `method_defined?` guard goes quiet at the
    next submodule bump; the block can go then.
  - Still needed, checked: `File.birthtime` (mruby-io defines it unimplemented so
    respond_to? is false; ours goes over File::Stat), `Kernel#system`,
    `Thread.each_caller_location`, Encoding names, unicode_normalize,
    RubyGems, `RUBY_RELEASE_DATE`, io/nonblock, io/wait, the Ractor
    stand-in, `patches/concurrent_engine.rb` (a semantic choice, not a gap),
    and the Rails-side patches (app_loader, rackup_handler,
    erb_implementation, source_annotation_extractor), which are not gaps in
    PicoRuby.

## 2026-12-06: WEBrick runs on PicoRuby

- With picoruby-socket's sockets as IO objects (PicoRuby branch
  picoruby-socket-io: `BasicSocket < IO` where mruby-io is in the build,
  `Socket.tcp_server_sockets`, `TCPServer.for_fd`, `accept_nonblock(exception:
  false)`, `addr`, `shutdown`, `IO#readpartial`/`read_nonblock`/`to_io`/
  `wait_readable` on IO while mruby-io lacks them, `Socket.gethostname`),
  WEBrick serves: $S/wb/hello.rb answers GET, POST and three concurrent
  requests, slow.rb (a 1 s handler) answers four concurrent requests in
  1.03 s wall. Its access log works too.
- Two shims here, both for mruby-task-thread gaps: `ThreadGroup`
  (lib/picoruby_rails/thread_group.rb; WEBrick's `start` makes a group
  per connection thread) and a cooperative `IO.select`
  (lib/picoruby_rails/io_select.rb). Without the latter the server
  accepted and never answered: mruby-io's `IO.select` with no timeout blocks
  in C, so the handler thread started for a connection cannot run until
  the next connection arrives; with a timeout it is cut short by the VM's
  4 ms tick and answers an empty, truthy `[[], [], []]`. The shim probes
  with no timeout and `sleep_ms` between probes. mruby-task-thread, which
  already makes `Kernel#sleep` cooperative, is where both belong.
- Also seen: picoruby-io-console defined `IO#read_nonblock` as the console
  read for every IO (fixed on the branch: it is STDIN's now); and the host
  picoruby binary ignores `kill -INT` for any program with no Ruby trap (a
  bare `picoruby -e 'sleep 100'` survives it, on master too), so Ctrl-C
  does not stop WEBrick; `rails server` on por's own server traps INT
  itself in `accept`. A PicoRuby follow-up.
- Limits: a blocking read (`gets`, a request body) holds the VM until data
  arrives; `local_address` is nil.

## 2026-12-07: lib/ audit against PicoRuby master (cd0d5f73)

- Gone now: `lib/picoruby_rails/file_test.rb` (mruby-io defines a
  working `File.birthtime` where the platform has one, so the shim's
  `respond_to?` guard never fired; the "still needed" line above was
  wrong), `lib/delegate.rb` (byte for byte CRuby's, which is on the load
  path after lib/), `lib/digest/sha256.rb` (no such CRuby feature, and
  nothing requires it). All smokes unchanged; examples/blog `prails test`
  7 runs, 0 failures.
- Dead once por builds on PicoRuby master: a built-in of the same name
  wins over lib/ for `thread`, `monitor` (host-full builds
  mruby-task-thread and mruby-task-monitor, d69c8b2d, so build_config.rb's
  two gem lines go too), `io/wait`, `io/nonblock` (picoruby-socket) and
  `digest` with md5/sha1/sha2 (picoruby-digest, cd0d5f73).
  `picoruby_rails/io_select.rb` too: picoruby-socket replaces
  `IO.select` for every IO (b1f4c2c8), and a bare `IO.select` there lets
  other threads run, keeps its timeout and wakes on data.
- Breaks on PicoRuby master: `lib/openssl.rb` subclasses `Digest::Class`
  from our digest.rb, which the built-in Digest has not; `require
  "openssl"` raises NameError. The built-in also lacks `Digest::X.file`,
  `dup` shares the state with the original, and `==` is false against a
  hex string and an equal digest. Fix in picoruby-digest, then adapt
  openssl.rb.
- Still waiting on the mruby pin: thread_group.rb (#7921), timeout.rb
  (falls back to CRuby's with ThreadGroup), `const_source_location` (#7914).

## 2026-12-07: digest from picoruby-digest

- Gone: `lib/digest.rb` and `lib/digest/{md5,sha1,sha2}.rb`. picoruby-digest
  (cd0d5f73, with picoruby/picoruby#615 for `Digest::Class`,
  `Digest::Instance`, `file` and an independent `dup`) gives `digest`,
  `digest/md5`, `digest/sha1` and `digest/sha2`, with MD5 from MbedTLS.
- `OpenSSL::Digest` is a `Digest::Class` over a picoruby-digest instance:
  update, reset and a private finish, as CRuby's Digest::Class asks of a
  subclass. Checked against CRuby for MD5/SHA1/SHA256 digests, `dup`,
  HMAC and PBKDF2 (the same output; an unknown algorithm still raises
  RuntimeError, not DigestError). All smokes unchanged; examples/blog
  `prails test` 7 runs, 0 failures.
- Needs a PicoRuby with #615: without it `require "openssl"` raises
  NameError, as it already does on PicoRuby master.

## 2026-12-08: built-ins of PicoRuby master in place of lib/

- Gone: `lib/thread.rb`, `lib/monitor.rb`, `lib/io/wait.rb` and
  `lib/io/nonblock.rb` (a built-in of the same name is already loaded, so
  `require` answers false and never reaches them), the two mruby-task gem
  lines of build_config.rb (host-full.rb has them),
  `picoruby_rails/io_select.rb` (picoruby-socket's `IO.select` lets the
  other threads run; ours only polled it) and the `RUBY_RELEASE_DATE`
  fallback (picoruby/picoruby#619).
- Checked on PicoRuby master 71127150: all smokes unchanged; examples/blog
  `prails test` 7 runs, 0 failures; `prails s` answers 4 concurrent
  requests for /posts in 0.34 s.
- Found on the way: on a fresh checkout Rails' first boot writes
  tmp/local_secret.txt with `File.binwrite(path, key, perm: 0o600)`, and
  mruby-io's `IO.binwrite` takes no options (the Hash becomes the offset:
  TypeError from seek); `IO.write` takes `perm:` but creates the file
  0644. Our earlier runs had the file already. Fix in mruby-io.

## 2026-12-08: StringScanner from picoruby-strscan

- Gone: `lib/strscan.rb`. picoruby-strscan (picoruby/picoruby#627,
  c2065333; built by host-full.rb) is StringScanner in Ruby over
  `Regexp#__smatch`, which matches anchored at the scan pointer, and finds
  a String pattern byte by byte, binary data too.
- Ours searched the rest of the String on every scan and dropped a match
  that did not start at the pointer: a scan that fails read the whole
  rest. `"word " * 4000` with a failing `scan(/\d+/)` per token: 1450 ms
  ours, 19 ms built in; an ERB-like 26 KB template: 18 ms and 9 ms.
- All smokes unchanged; examples/blog `prails test` 7 runs, 0 failures.
- Checked on PicoRuby master eb2bba5b.

## 2026-12-08: Date and DateTime from picoruby-date

- Gone: `lib/date.rb`. picoruby-date (PicoRuby branches picoruby-date,
  picoruby-date-parse, picoruby-datetime; three stacked PRs) gives Date,
  Date.parse/_parse/strptime and DateTime on the mruby VM, built by
  host-full.rb.
- Fixed on the way, against CRuby: the shim put negative years a day off
  (Hinnant's C floor idiom under Ruby's floored division), returned a
  DateTime for Date + a fraction (CRuby keeps the fraction in the Date),
  made Date#to_date a copy, wrote jisx0301 without the era, answered a
  Date for Date.parse("2024") (CRuby raises), and had hour, to_i and the
  rest public on Date (private or absent in CRuby).
- All smokes unchanged; examples/blog `prails test` 7 runs, 0 failures,
  on a fresh checkout: Rails wrote tmp/local_secret.txt itself (0600) now
  that PicoRuby's mruby has IO.binwrite with perm: (mruby#7936).

## 2026-12-09: Kernel#system from PicoRuby

- Gone: `lib/picoruby_rails/system.rb` (Kernel#system and Kernel#` over
  IO.popen). PicoRuby master (#632, then e30fe02a and 1adab435) builds
  mruby-process-spawn into the POSIX mruby builds: Kernel#system,
  Process.spawn and backticks run host commands, and r2p2 hands the
  terminal to the command while it runs.
- Against CRuby, 16 probes answer the same: true/false/nil (a missing
  command), a list of words, a shell line, an env Hash, in:/out:/err: as
  paths, out: as an IO, File::NULL, exception: true, $?.exitstatus, and
  backticks with their status.
- All smokes unchanged; examples/blog `prails test` 7 runs, 0 failures.
  Checked on PicoRuby master 6e1da20f.

## 2026-12-09: the shims PicoRuby's mruby pin made unnecessary

- PicoRuby's mruby pin (a51fac84c) has ThreadGroup in mruby-task-thread
  (mruby/mruby#7921) and Module#const_source_location in mruby-metaprog
  (mruby/mruby#7914), which the 2026-12-07 entry was waiting for.
- Gone: `lib/picoruby_rails/thread_group.rb`, the const_source_location
  half of `module.rb`, and `lib/timeout.rb`. The timeout gem's timeout.rb
  loads now and times out: `Timeout.timeout(0.3) { sleep 2 }` raises
  Timeout::Error after 0.3 s, where the stub ran the block to the end.
- Gone too: `lib/tmpdir.rb`. It only loaded CRuby's tmpdir.rb when the
  build has File::Stat, and this project's build always has it
  (mruby-file-stat); CRuby's file is found on the load path by itself.
- All smokes unchanged; examples/blog `prails test` 7 runs, 0 failures.
  Checked on PicoRuby master 6e1da20f.

## 2026-12-09: BigDecimal from picoruby-bigdecimal

- Gone: `lib/bigdecimal.rb` and `lib/bigdecimal/util.rb`. picoruby-bigdecimal
  (PicoRuby #635 and #636) gives BigDecimal, Kernel#BigDecimal, bigdecimal/util,
  `**`/`power`/`sqrt` and BigMath.exp/log on the mruby VM, built by
  host-full.rb, with CRuby 4.1's precision rules.
- The shim held an exact Rational, so it never rounded as BigDecimal does:
  of 51 probe expressions, about 30 answered unlike CRuby's bigdecimal
  4.1.3. Among them: summing BigDecimal(1)/i for i in 1..300 raised
  RangeError, `BigDecimal(nil)` was 0, `BigDecimal("1") + nil` was 1,
  `BigDecimal(1.23456, 3)` ignored the precision, `round(half: :even)`
  raised, and `/` kept 20 digits where CRuby keeps 32.
- Now 108 of the 110 probe output lines match CRuby. The two that do not:
  `BigDecimal.new`'s NoMethodError message names Class (mruby's wording),
  and `1 == BigDecimal("1")` is false until mruby's Integer#== asks the
  other operand (mruby#7991, merged, not in PicoRuby's mruby pin yet).
- Per call, against the shim: parse 4.4 us (6.2), + 1.5 (1.1), * 1.3
  (1.1), round(2) 0.6 (2.4), to_s("F") 1.6 (5.1). On long numbers it is
  far behind CRuby's C: 2000 rounds of x * 1.0001 / 1.00005 (precision
  39770 at the end) take 3.5 s, CRuby 0.09 s.
- Not CRuby's yet (the gem's README lists them): a shift past about
  250,000 digits raises RangeError (mruby-bigint's 10**n cap), and
  BigDecimal(float, 13 or 14) can differ in the last digit.
- All smokes unchanged; examples/blog `prails test` 7 runs, 0 failures.
  Checked on PicoRuby master d3b69a9d.

## 2026-12-09: Thread.each_caller_location from mruby

- Gone: `lib/picoruby_rails/caller_locations.rb`. PicoRuby's mruby
  sync (4accf7f9) has mruby/mruby#7938: mruby-kernel-ext's
  Thread.each_caller_location, with Ruby 3.4's start and length.
- Against CRuby, the frames it yields match with no arguments, with a
  start, with a start and a length, and with no caller. Labels are
  mruby's Location#label ("outer", where CRuby 3.4 says "Object#outer"),
  as they were through the shim.
- Needs a PicoRuby build from master 4accf7f9 or later.
- All smokes unchanged; examples/blog `prails test` 7 runs, 0 failures.
  Checked on PicoRuby master d3b69a9d.

## 2026-12-09: Pathname from picoruby-pathname

- Gone: `lib/pathname.rb`, which loaded CRuby's pathname_builtin.rb from a
  ruby checkout, wrote the C methods of pathname.c in Ruby, then loaded
  the standard library's pathname.rb. The picoruby-pathname gem
  (PicoRuby #637) is that port in PicoRuby, with find,
  rmtree and Pathname.mktmpdir, and `require "pathname"` takes it before
  the load path.
- Against CRuby, a probe of path arithmetic, find without a block,
  Pathname.mktmpdir with and without a block, mkpath and rmtree answers
  the same.
- Already broken before this, and still: `Pathname#find` with a block,
  since CRuby's find.rb asks `Encoding.find("filesystem")`, which the
  Encoding shim does not know.
- All smokes unchanged; examples/blog `prails test` 7 runs, 0 failures.
  Checked on PicoRuby master d3829d15.

## 2026-12-10: Rails execs the app's bin/rails itself

- Gone: `patches/app_loader.rb`. PicoRuby's mruby pin (ceca22c3d) has
  mruby-task 023619b5d, which ticks from a thread on POSIX instead of an
  interval timer, so a program exec'ed from PicoRuby is no longer killed
  by SIGALRM. `Rails::AppLoader.exec_app` execs `Gem.ruby` (bin/picoruby,
  which is bin/por) on the app's bin/rails, as on CRuby. `exe/bundle`
  execs too, instead of running the command under system and reprinting
  its output when done; the exit status is the command's own (an unknown
  rails command 1, an unknown bundle command 15).
- Checked in examples/blog on PicoRuby master d3829d15: prails -v, prails
  runner, bundle exec rails -v, bundle -v.
- Found on the way: mruby has no `Exception#detailed_message` or
  `#full_message`. `Rails::Command.invoke` calls detailed_message on an
  unrecognized command and dies with NoMethodError instead of its
  "Unrecognized command" message. Candidate for mruby.

## 2026-12-10: examples/blog's databases are files, as rails new writes them

- `config/database.yml` names storage/development.sqlite3 and
  storage/test.sqlite3 again, `config/environment.rb` no longer loads
  db/schema.rb, and `migration_error` and `maintain_test_schema` are back
  to their defaults: the config is the template's (--minimal) in full now.
  picoruby-sqlite3 opens the host's files (host-full.rb builds it with
  SQLite's unix VFS), where it once raised CantOpenException, which is why
  the databases went to `:memory:` (5fdeb63).
- `prails db:prepare` makes both databases and loads the schema; `prails
  test` 7 runs, 0 failures, on a first run and a second, with
  maintain_test_schema checking the test schema itself. The data lasts
  across servers now.
- Needed for WEBrick, which serves on threads: each thread took a
  connection of the pool, and with `:memory:` a database of its own,
  empty.

## 2026-12-10: WEBrick serves rails server

- Gone: `lib/picoruby_rails/http_server.rb` (one request at a time,
  one per connection) and `patches/rackup_handler.rb`. On PicoRuby master
  d3829d15 WEBrick runs as it is: what the 2026-12-06 spike needed is in
  (picoruby-socket's sockets are IOs, its IO.select lets the other threads
  run, mruby-task-thread has ThreadGroup), plus IO.copy_stream, which
  WEBrick sends a file body with: mruby-io-copy-stream is in the mruby
  pin but not in host-full.rb, so build_config.rb here builds it. Without
  it a static file came back 200 with 0 bytes.
- The `picoruby` handler is rackup's WEBrick one with the defaults of
  `rails server` (127.0.0.1:3000) and POR_RAISE; `puma` names the same,
  so rackup's default, which tries puma first, is it, and the patch that
  made it the default goes. `webrick` is in the Gemfile; bin/por takes the
  gem from CRuby's when an app's bundle has none (a generated app names
  puma).
- examples/blog over WEBrick, as the default and as `-u puma`: index,
  create (302 to show), show with the UTF-8 title and body, HEAD, 404,
  icon.png in full (4166 bytes), keep-alive reused the connection, 20
  sequential GET /posts in 2.9 s, 8 concurrent in 0.72 s, SIGINT stops it.
  Boot to /up in 8 s. All smokes unchanged; `prails test` 7 runs, 0
  failures.
- Candidate for PicoRuby: mruby-io-copy-stream in host-full.rb. Done:
  picoruby/picoruby#656 (2026-12-14); build_config.rb here no longer adds it.

## 2026-12-10: YAML's API from picoruby-yaml

- `lib/psych.rb` (105 lines: Psych over picoruby-yaml, with its own load
  options, safe_* names, error classes and tag tables) is down to
  `require "yaml"`, and `lib/yaml.rb` to `Psych = YAML` and the two
  version constants. picoruby-yaml (PicoRuby #638)
  gives YAML CRuby's load/safe_load/unsafe_load and their _file forms with
  their keywords, dump/safe_dump with an io, the tag tables and the errors.
  `Psych = YAML` stays here: the gem keeps the name YAML only.
- Unlike the shim, safe_load now refuses a Symbol it is not permitted
  (Psych::DisallowedClass) and load/safe_load an alias without
  `aliases: true` (Psych::AliasesNotEnabled), and an empty document loads
  as nil, not {}, as in CRuby.
- picoruby-yaml's parser already loaded the YAML Rails and the blog load
  (the en.yml locales of Active Support, Active Model, Active Record,
  Action View and the app template; the blog's database.yml and en.yml)
  as CRuby does: 7 of 7 the same.
- Not CRuby's yet: malformed YAML (`a: [1`) loads as text where CRuby
  raises Psych::SyntaxError, a `:sym:` key loads as `{"" => "sym: ..."}`,
  every Hash key loads as a String, and tags in a document are not read.
  Psych::Coder and YAML::Omap are still absent.
- All smokes unchanged; examples/blog `prails test` 7 runs, 0 failures.
  Checked on PicoRuby master 8cfec3ca.

## 2026-12-10: OpenSSL from picoruby-openssl

- Gone: `lib/openssl.rb` (327 lines). picoruby-openssl (a PicoRuby branch,
  not yet a PR) is that layer in PicoRuby, built by host-full.rb: Digest,
  HMAC, PKCS5 and KDF, Cipher (AES-CBC and AES-GCM over MbedTLS::Cipher),
  Random and the comparisons, with tests against CRuby's openssl 4.0.2.
- Fixed on the way, against CRuby: `Cipher#name` answers "AES-256-GCM"
  (the shim downcased it), an unknown digest raises
  OpenSSL::Digest::DigestError and an unknown cipher CipherError (both
  were RuntimeError), a wrong GCM tag raises Cipher::AuthTagError, a
  missing key raises CipherError ("key not set") instead of a TypeError
  from Mbed TLS, SHA384 and SHA512 are there, and `OpenSSL.secure_compare`
  and `OpenSSL::KDF.pbkdf2_hmac` are new.
- All smokes unchanged (session-smoke's encrypted cookies go through
  Cipher and HMAC); examples/blog `prails test` 7 runs, 0 failures.
  Checked on PicoRuby master d28b51af plus the picoruby-openssl branch.

## 2026-12-10: mruby-file-stat's spec as it is

build_config.rb reopened mruby-file-stat's spec to drop its mruby-time
dependency, which picoruby-time conflicts with. The gem only calls
`Time.at` by name. **Upstream** fix: ksss/mruby-file-stat#37 leaves
mruby-time out when a gem configured before it declares a conflict with
it; the block here goes. Needs that checkout at or past the merge.
Smokes and examples/blog unchanged on a build with it.

## 2026-12-11: time.rb's methods from picoruby-time and picoruby-date

"time" leaves PREFER_FILE: `require "time"` takes picoruby-time as it is.
**Upstream** picoruby/picoruby#643: picoruby-time has Time#httpdate,
#rfc2822 (rfc822) and #rfc3339 on every VM, and picoruby-date carries the
`class << Time` half of CRuby's time.rb (time gem 0.5.0, copied as it is)
over its `Date._parse`: Time.parse, strptime, httpdate, rfc2822, xmlschema
(iso8601), rfc3339 and zone_offset. picoruby-time's Time.parse and the
others are stubs that `require "date"` and call again, so `require "time"`
alone has them, as on CRuby. Running the time gem's own tests against it
found three gaps fixed at the source: Time.utc/local/new take a month name
(time.rb's RFC 850 httpdate branch passes "Nov"), and Date._parse takes
"11/29" and a BC era mark. The one remaining difference is precision: a
parsed fraction of a second keeps microseconds, not nanoseconds. The
2026-11-14 entry has the story of loading CRuby's file instead.

## 2026-12-11: Zlib from picoruby-zlib

lib/zlib.rb (crc32 and adler32 in Ruby, everything else raising
NotImplementedError) goes. **PicoRuby** now has picoruby-zlib in host-full
(picoruby/picoruby#641):
CRuby's Zlib API over a deflate of its own (a port of spinel's sp_zlib.c to
mruby's API): deflate/inflate, gzip/gunzip, the Deflate and Inflate streams,
GzipWriter/GzipReader over an IO. ActiveSupport::Gzip round trips and a cache
entry compresses now. Smokes and examples/blog unchanged on a build with it.

## 2026-12-13: the DRb shim goes

"drb" leaves PREFER_FILE, and with it BUILTIN_CONSTANTS (picoruby-drb's
DRb dropped on the first require of the gem, so the gem's file could
define its own) and UNAVAILABLE (`require "drb/unix"` answering false,
there being no UNIX sockets). **Upstream** rails/rails#60471:
`active_support/testing/parallelization` required drb and drb/unix when
it loaded, which `active_support/test_case` does, so every test process
loaded DRb; the server and worker of the process parallelization now load
it when that starts. Nothing under `prails test` requires drb: the Etc
shim says one processor, and the blog is below the threshold besides.
picoruby-drb's DRb stays defined, as the built-in has it; nothing looks
at it. Smokes and examples/blog unchanged on that Rails.

## 2026-12-13: Array#to_ary from mruby

The `Array#to_ary` shim goes: mruby defines the identity itself since
bc4972d3e (2026-12-10), beside `to_a` and `to_s`, and PicoRuby's submodule
has it (ff763d28a, in master 5c332953). Action View's collection
rendering, `fields_for` and the renderer's `respond_to?(:to_ary)` checks
see the same method as on CRuby. The `Hash#merge` conversion stays, for
the reason in notes/patches/0010. Smokes and examples/blog unchanged on a
build from that PicoRuby.

## 2026-12-13: Psych named at boot

"yaml" and "psych" leave PREFER_FILE, and lib/yaml.rb goes. What was left
of the YAML shim since 2026-12-10 was `Psych = YAML` and two version
constants, loaded by `require "yaml"` taking lib/yaml.rb over the
built-in gem. picoruby-yaml's YAML is there at boot, so
lib/picoruby_rails/psych.rb names it Psych then, with YAML::VERSION
"0.0.0-por" for Active Record's YAML column coder, the one reader of the
version. LIBYAML_VERSION had no reader in Rails or the bundled gems and
is gone. lib/psych.rb stays as an empty file for a bare `require "psych"`
(nothing in the gems requires it; rails console wants psych/y for `y`,
which por never had). `require "yaml"` answers false now, as the
built-in gem counts as loaded. PREFER_FILE is down to logger and uri.
Smokes and examples/blog unchanged.

## 2026-12-13: RbConfig from picoruby-rbconfig

lib/rbconfig.rb (a made-up table: /usr/local paths, "cc", RUBY_PLATFORM
as host_os) goes. **PicoRuby** picoruby/picoruby#650 adds
picoruby-rbconfig to host-full: RbConfig.ruby is the running executable's
real path, and RbConfig::CONFIG is filled from it and from the build:
bindir and ruby_install_name from the executable (so thor's ruby_command,
which the generated binstubs' shebang comes from, names the binary that
runs), the directory keys under its prefix, host_os and the platform keys
from mruby's compile-time platform.h ("darwin", the spelling CRuby's
patterns match; RUBY_PLATFORM stays "arm64-Darwin" from uname), the
version parts, EXEEXT, DLEXT and GCC. The readers under por: the logger
gem requires rbconfig; concurrent-ruby, minitest and thor read host_os;
Active Support reads rubylibdir and libdir as backtrace prefixes; Active
Record reads EXEEXT; WEBrick's CGI handler reads RbConfig.ruby at load.
No UNICODE_VERSION, as before: Active Support only stores it. Smokes and
examples/blog unchanged on a build with the gem.

## 2026-12-14: Etc from picoruby-etc

lib/etc.rb (nprocessors 1, getlogin from $USER) goes. **PicoRuby**
picoruby/picoruby#654 adds picoruby-etc to host-full: nprocessors from
the OS (the affinity mask on Linux, sysconf elsewhere), getlogin as
CRuby's (getlogin(3), then $USER), getpwuid/getpwnam/getgrgid/getgrnam
answering Etc::Passwd and Etc::Group structs with CRuby's ArgumentError
for an unknown account, and uname. The readers under por: concurrent-ruby,
minitest and rake read nprocessors; DRb's UNIX server and WEBrick read
getpwnam/getgrnam; pp reads getpwuid/getgrgid for a File::Stat.

What stays here is one override, lib/picoruby_rails/etc.rb:
Etc.nprocessors answers 1. With the real count, Rails parallelizes any
test suite over 50 tests across that many forked workers (the host build
answers true to Process.respond_to?(:fork)), and the workers report to the
runner over DRb's UNIX socket server, which does not exist yet. The
override goes when it does. Smokes and examples/blog unchanged on a build
with the gem.

## 2026-12-15: DRb from the drb gem, and the parallel test runner with it

PicoRuby has UNIX sockets now (picoruby/picoruby#661: `UNIXSocket` and
`UNIXServer` on the host build), so the drb gem's `drb/unix` loads and
Active Support's process parallelization can run: the runner serves a
DRb queue over a `drbunix:` socket, forks a worker per processor, and each
worker takes tests from the queue and reports results back over DRb.

"drb" is back in PREFER_FILE: `require "drb"` takes the gem's file over
picoruby-drb, whose DRb speaks its own protocol over TCP and WebSocket
and has none of the gem's classes. The built-in DRb constant is dropped
the first time drb is required (BUILTIN_CONSTANTS), as the shim did
before 2026-12-13, so the gem's file defines its own. And the one
override that waited for this, `Etc.nprocessors` answering 1, goes:
picoruby-etc's real count stands, and a suite over the threshold (50
tests) parallelizes as on CRuby. `PARALLEL_WORKERS=2 prails test` on
examples/blog runs its 7 tests in two forked workers.

`rails test` reaches that runner in a second process: Rails' CLI
re-executes the app's bin/rails (`exec RUBY, "bin/rails"`), which bin/por
puts on PATH as `picoruby` so the new process has the shims too. Anything
to be in effect for the tests must therefore come from the shims, not
from the command line of the first process.

What stood in the way, each fixed at its source, with a shim here until
the fix reaches PicoRuby:

- **PicoRuby** picoruby/picoruby#662: picoruby-marshal wrote
  every Integer as an `'i'` record of at most four bytes, so an Integer
  beyond 32 bits came back truncated (`1 << 40` as 0). DRb passes object
  ids as its references (the reporter the worker reports to), which on a
  64-bit host are such numbers; the server answered `RangeError: invalid
  reference` and closed the connection. The fix writes CRuby's `'i'` and
  `'l'` (Bignum) records, byte for byte. No shim: PicoRuby master needs
  the fix (the builtin Marshal is the one in use).
- **PicoRuby** picoruby/picoruby#663: `ENV["X"] = nil` raised
  TypeError; CRuby removes the variable. Active Record's per-worker
  database setup restores `ENV["VERBOSE"]` that way. No shim either.
- **mruby** mruby/mruby#8045: `Kernel#raise` took two arguments;
  CRuby's third is the backtrace, and the drb gem re-raises every
  connection failure as `raise(DRbConnError, $!.message, $!.backtrace)`.
  Shim: lib/picoruby_rails/kernel.rb, which costs a frame in every
  backtrace ("in raise") while it is in.
- **mruby** mruby/mruby#8046: `Symbol#id2name`, which the drb
  gem writes method names with. Shim: lib/picoruby_rails/symbol.rb.
- **mruby** mruby/mruby#8047: `Process.setproctitle`,
  which each worker names itself with; mruby-process gets it through its
  HAL, and the POSIX port writes the title over the argv strings as
  CRuby does (matz's follow-up be10bc226), so `ps` shows it on Linux and
  macOS. Shim: lib/picoruby_rails/process.rb keeps the title and
  tells ps nothing.
- **mruby** mruby/mruby#8048: fork(2) copies every task of the VM
  into the child, so the parent's threads ran on in the worker: the
  runner's DRb accept loop kept going there, on the same listening
  descriptor, and the worker's `DRb.stop_service` joined that thread
  forever. CRuby leaves only the forking thread. mruby-task-thread now
  ends the other threads in the child (their tasks terminated at once,
  without ensure clauses). Shim: lib/picoruby_rails/process.rb does
  the same around `Process.__fork` until then.

Outside the runner nothing changes: `require "drb"` was unused under por
before, and the blog and the smokes run as they did.

## 2026-12-17: logger and drb leave PREFER_FILE; PicoRuby's require takes the file itself

PicoRuby's host build initializes picoruby-logger and picoruby-drb on
`require` instead of at boot (picoruby/picoruby#674, Part 1 of #664:
mruby's `spec.lazy_init`, from mruby/mruby#8066), and with
`PICORB_REQUIRE_LOAD_PATH_FIRST` its `require` looks on `$LOAD_PATH`
before it initializes such a gem. A bundle's logger.rb or drb.rb is
therefore the one loaded, with no help from here: "logger" and "drb"
leave PREFER_FILE, and BUILTIN_CONSTANTS goes with them (picoruby-drb's
DRb is not defined at boot any more, so there is nothing to drop). The
gems' files are what load: `Logger::VERSION` is defined and
`Logger#level` is an Integer; `DRb::DRbServer` is defined. The smokes and
`prails test` on examples/blog run as before.

"uri" stays: picoruby-net-http depends on picoruby-uri, and mruby
initializes a lazy gem's lazy dependencies along with it, without
`require`, so a program's uri.rb and the built-in would be mixed; the
PicoRuby build refuses the pair for now. The fix is on the mruby side
(an init that leaves the dependencies to the embedder), then uri and
net-http follow in PicoRuby, and "uri" leaves too.

Needs PicoRuby at picoruby/picoruby@7c6afa89 or later.

## 2026-12-18: uri leaves PREFER_FILE, and PREFER_FILE goes

mruby ff10a47ed (mruby/mruby#8068) makes `mrb_gem_init_by_name()`
initialize the named gem alone, and PicoRuby's host build marks
picoruby-uri and picoruby-net-http lazy too (picoruby-require's guard
against a lazy gem depending on a lazy gem goes with it): net-http's
mrblib requires `uri`, so the dependency goes through PicoRuby's
`require`, load path first, and the bundle's uri.rb is the one loaded
whichever of the two a program asks for first. "uri" was the last
entry of PREFER_FILE, so the list, PREFERRED_LOADED and the branch in
`__por_require_with_patches` go. Needs PicoRuby dda90ef9 or later (picoruby/picoruby#675, which
moves its mruby submodule to ff10a47ed).

## 2026-12-18: PicoRuby's host build is build_config/default.rb

picoruby/picoruby#678 made the full host build the default: what was
`build_config/host-full.rb` is `build_config/default.rb` (bare `rake`,
`rake host:prod` and `rake host:debug` build it), and the old
default.rb is `build_config/picoruby.rb`. build_config.rb here loads
default.rb now. With MRUBY_CONFIG given, as bin/build-picoruby does,
PicoRuby's `rake` still builds `:all` into MRUBY_BUILD_DIR, so the build
here stays in build/. picoruby/picoruby#677 added `rake test:gems:host`,
which tests that build's gems without picoruby-vfs. Needs PicoRuby
d0b70b58 or later; host-full.rb is gone there.

## 2026-12-19: mruby-stringio and mruby-io-stat come with default.rb

picoruby/picoruby#679 (3f9601ef) added `mruby-stringio` and
`mruby-io-stat` (with its mruby-time dependency dropped, as here) to
`build_config/default.rb`. build_config.rb here loaded default.rb and
added the two itself; now it only loads default.rb. Needs PicoRuby
3f9601ef or later; against an older checkout StringIO and File.stat
are missing from the build.

## 2026-12-19: picoruby-rails as a gem

The repo is a gem now (`picoruby-rails.gemspec`): an app adds it to
its Gemfile, `bundle install`s on CRuby, and `bundle exec prails` runs
the app's rails command on an installed PicoRuby. What was learned on
the way:

- A version compare cannot tell an adequate PicoRuby from an old one:
  master has reported 4.0.6 since 2026-09-29, the day 4.0.5 shipped,
  and what Rails needs (mruby-stringio, mruby-io-stat in default.rb)
  landed 2026-12-19. So `prails` probes the features themselves, on
  PicoRuby, before anything else (`lib/picoruby_rails/check.rb`).
  Homebrew's formula builds `build_config/default.rb`, so `brew install
  --HEAD picoruby` is a PicoRuby prails runs on; the stable bottle is not.
- The stand-ins under `lib/` (`puma.rb`, `psych.rb`, `bundler.rb`, ...)
  are on CRuby's load path too once the app bundles the gem, and
  Bundler's load-path order is not ours to pick. Each starts with a
  `RUBY_ENGINE` guard that, on CRuby, `load`s the next file of the same
  name on `$LOAD_PATH` (`pass_through.rb`). A one-line `return
  PicoRubyRails.pass_through(__FILE__) unless ...` compiles on both
  engines but CRuby warns "argument of top-level return is ignored";
  the guard is a block with a bare `return`. No gem has a
  `rackup/handler/puma.rb` on CRuby (puma 8 has `rack/handler/puma.rb`,
  and rackup rescues the LoadError and tries that), so the guard's
  LoadError there is the real-world behavior, verified identical with
  and without the gem's `lib/` first.
- The lock is the Gemfile's that Bundler finds (`BUNDLE_GEMFILE`, else
  the nearest above the current directory); `bin/por`'s own rule (a
  lock naming railties, else the repo's Gemfile) is gone, and
  `examples/blog` has a bundle of its own (the gem by path; its lock is
  ignored like the root one, for the same `remote:` reason).
- The design review caught a loop: the launcher puts the gem's
  `libexec/` first on the PATH of what PicoRuby starts, so that
  `picoruby` (binstub shebangs, `Gem.ruby`'s basename) is the launcher
  again; the launcher's own PATH search for `picoruby` would then find
  itself. It skips its own `libexec/`, exports `PICORUBY` to children,
  and the `bundle` stand-in stays off PATH under
  `lib/picoruby_rails/exe/`. CRuby's `bindir` follows `libexec/` on
  that PATH so `ruby` and `bundle` are the CRuby that ran prails.

## 2026-12-19: examples/blog removed

The example app was `rails new blog --minimal --skip-bundle --skip-git`
plus one scaffold, and nothing else: `prails new` writes the same app,
and the gem route (README) is the test of it now. The entries above that
name it describe runs against that app at the time.

## 2026-12-20: renamed to picoruby-rails

The gem is `picoruby-rails` (was `picoruby-on-rails`): `picoruby-rails.gemspec`,
`lib/picoruby_rails.rb`, `lib/picoruby_rails/`, module `PicoRubyRails`. `prails`,
`bin/por` and the `POR_*` environment variables keep their names. An app's Gemfile
line is `gem "picoruby-rails", require: false`; the binstub command is `bundle binstubs
picoruby-rails`.
