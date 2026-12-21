# The CRuby-side tests: `bundle exec rake test` at the repo root. They cover
# what the PicoRuby-side tests (test/picoruby/, rake test:picoruby) cannot: the gem's
# behavior on CRuby, and the launcher before it execs PicoRuby.
require "minitest/autorun"

PICORUBY_RAILS_ROOT = File.expand_path("..", __dir__)
# the PicoRuby the end-to-end tests run: $PICORUBY, else the first picoruby on PATH
PICORUBY = ENV["PICORUBY"] || ENV["PATH"].to_s.split(File::PATH_SEPARATOR).map { |d| File.join(d, "picoruby") }.find { |f| File.file?(f) && File.executable?(f) } ||
  abort("test: set PICORUBY to a PicoRuby host build, or put one on PATH")
