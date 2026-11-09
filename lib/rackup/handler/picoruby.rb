# `rails server -u picoruby` / `rackup -s picoruby`: the HTTP server in
# picoruby_on_rails/http_server.rb as a Rackup handler.
require "picoruby_on_rails/http_server"

module Rackup
  module Handler
    class PicoRuby
      def self.run(app, **options)
        yield nil if block_given?
        PicoRubyOnRails::HTTPServer.run(app, host: options[:Host] || "127.0.0.1", port: (options[:Port] || 3000).to_i)
      end

      def self.valid_options
        { "Host=HOST" => "Hostname to listen on (default: 127.0.0.1)", "Port=PORT" => "Port to listen on (default: 3000)" }
      end
    end

    register :picoruby, PicoRuby
  end
end
