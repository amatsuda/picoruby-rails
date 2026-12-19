# require "bootsnap/setup": Bootsnap.default_setup, a no-op (lib/bootsnap.rb)
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
require "bootsnap"
Bootsnap.default_setup
