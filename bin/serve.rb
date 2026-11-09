# Driver for bin/serve: load an app's config.ru and serve it over HTTP.
app_dir = File.expand_path(ARGV[0] || ".")
port = (ARGV[1] || 3000).to_i
Dir.chdir(app_dir)
require "rack"
require "picoruby_on_rails/http_server"
app = Rack::Builder.parse_file(File.join(app_dir, "config.ru"))
# POR_RAISE=1: let exceptions out of Rails to the server's log instead of
# the 500 page
if ENV["POR_RAISE"] && defined?(Rails)
  Rails.application.env_config["action_dispatch.show_exceptions"] = :none
end
PicoRubyOnRails::HTTPServer.run(app, port: port)
