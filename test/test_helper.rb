# The CRuby-side tests: `bundle exec rake test` at the repo root. They cover
# what the PicoRuby-side tests (test/picoruby/, rake test:picoruby) cannot: the gem's
# behavior on CRuby, and the launcher before it execs PicoRuby.
require "minitest/autorun"

PICORUBY_RAILS_ROOT = File.expand_path("..", __dir__)
# the PicoRuby the end-to-end tests run: the checkout's build, or $PICORUBY
PICORUBY = ENV["PICORUBY"] || File.join(PICORUBY_RAILS_ROOT, "build/bin/picoruby")
