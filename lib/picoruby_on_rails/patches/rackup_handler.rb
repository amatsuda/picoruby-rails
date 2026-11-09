# Rackup::Handler.default after `require "rackup/handler"`: rackup picks the
# first of puma, falcon and webrick that loads, and none runs on PicoRuby
# (Puma is a C extension; WEBrick wants IO.select and the full Socket API).
# The default is the PicoRuby handler (rackup/handler/picoruby.rb) unless
# RACKUP_HANDLER names another, so `rails server` needs no -u.
module Rackup
  module Handler
    class << self
      alias __por_default default

      def default
        return __por_default if ENV[RACKUP_HANDLER] || ENV[RACK_HANDLER]
        get(:picoruby)
      end
    end
  end
end
