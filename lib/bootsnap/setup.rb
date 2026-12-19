# require "bootsnap/setup": Bootsnap.default_setup, a no-op (lib/bootsnap.rb)
unless RUBY_ENGINE == "mruby"
  require "picoruby_on_rails/pass_through"
  PicoRubyOnRails.pass_through(__FILE__)
  return
end
require "bootsnap"
Bootsnap.default_setup
