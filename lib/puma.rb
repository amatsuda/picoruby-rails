# Puma, stubbed. Shim: a generated app's Gemfile has puma, and PicoRuby
# cannot load its C extension (puma_http11), so the gem's own puma.rb is
# shadowed by this file, which has the constants code asks a server for.
# The server is WEBrick (rackup/handler/picoruby.rb): the "puma"
# Rackup handler (rackup/handler/puma.rb here) runs it, so `rails server`,
# `rails server -u puma` and `rackup -s puma` all serve on PicoRuby. There
# is no Puma::Server, Puma::Launcher or Puma::Configuration: config/puma.rb
# is read by puma alone and is not read here.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
module Puma
  module Const
    PUMA_VERSION = VERSION = "0.0.0-por"
    CODE_NAME = "PicoRuby on Rails"
    PUMA_SERVER_STRING = ["puma", PUMA_VERSION, CODE_NAME].join(" ")
  end

  def self.stats_hash = {}
  def self.stats = "{}"
end
