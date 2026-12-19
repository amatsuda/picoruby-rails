# require "bundler/setup": the mocked Bundler (lib/bundler.rb) reads the
# Gemfile; the load path is bin/por's.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
require "bundler"
Bundler.setup
