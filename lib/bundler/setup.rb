# require "bundler/setup": the mocked Bundler (lib/bundler.rb) reads the
# Gemfile; the load path is bin/por's.
unless RUBY_ENGINE == "mruby"
  require "picoruby_on_rails/pass_through"
  PicoRubyOnRails.pass_through(__FILE__)
  return
end
require "bundler"
Bundler.setup
