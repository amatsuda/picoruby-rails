# `rails server`, `rails server -u picoruby`, `rackup -s picoruby`: WEBrick,
# through rackup's own handler for it. WEBrick runs on PicoRuby as it is:
# picoruby-socket's sockets are IOs and its IO.select lets the other
# threads run, and mruby-task-thread has the threads and ThreadGroups it
# wants. This handler adds the defaults of `rails server` (127.0.0.1:3000,
# where rackup's WEBrick has localhost:8080) and PICORUBY_RAILS_RAISE.
require "rackup/handler/webrick"

module Rackup
  module Handler
    class PicoRuby
      def self.run(app, **options, &block)
        # PICORUBY_RAILS_RAISE=1: let exceptions out of Rails to the server's log
        # instead of the 500 page
        if ENV["PICORUBY_RAILS_RAISE"] && defined?(Rails) && Rails.application
          Rails.application.env_config["action_dispatch.show_exceptions"] = :none
        end
        options[:Host] ||= "127.0.0.1"
        options[:Port] ||= 3000
        WEBrick.run(app, **options, &block)
      end

      def self.valid_options
        { "Host=HOST" => "Hostname to listen on (default: 127.0.0.1)", "Port=PORT" => "Port to listen on (default: 3000)" }
      end

      def self.shutdown
        WEBrick.shutdown
      end
    end

    register :picoruby, PicoRuby
  end
end
