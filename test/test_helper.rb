# The CRuby-side tests: `bundle exec rake test` at the repo root. They cover
# what the PicoRuby-side tests (test/picoruby/, rake test:picoruby) cannot: the gem's
# behavior on CRuby, and the launcher before it execs PicoRuby.
require "minitest/autorun"

POR_ROOT = File.expand_path("..", __dir__)
# the PicoRuby the end-to-end tests run: the checkout's build, or $PICORUBY
PICORUBY = ENV["PICORUBY"] || File.join(POR_ROOT, "build/bin/picoruby")
