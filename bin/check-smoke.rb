# Run with: bin/por bin/check-smoke.rb
# What prails checks a PicoRuby for before running Rails on it
# (lib/picoruby_rails/check.rb): one line per feature, then the
# missing ones, [] on an adequate build.
require "picoruby_rails/check"
PicoRubyRails::Check.print_report
p PicoRubyRails::Check.missing
