# require "bundler/setup": the mocked Bundler (lib/bundler.rb) reads the
# Gemfile; the load path is the launcher's.
unless RUBY_ENGINE == "mruby"
  require "picoruby_rails/pass_through"
  PicoRubyRails.pass_through(__FILE__)
  return
end
require "bundler"
Bundler.setup
