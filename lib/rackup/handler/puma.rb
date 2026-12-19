# `rails server -u puma` / `rackup -s puma`: the "puma" handler is the
# PicoRuby one (rackup/handler/picoruby.rb). Rackup::Handler.get(:puma)
# requires rackup/handler/puma first, which this file is on PicoRuby, the
# gem's rack/handler/puma.rb (Puma::Launcher, a C extension away) second.
# The constant is the same class, so Rails' use_puma? (a Handler::Puma
# name) stays false and Rails prints the listening address itself.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
require "puma"
require "rackup/handler/picoruby"

module Rackup
  module Handler
    register :puma, PicoRuby
  end
end
