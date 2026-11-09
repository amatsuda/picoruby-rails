NOTHING = Object.new
def probe(name, expected = NOTHING)
  r = yield
  if expected.equal?(NOTHING) || r == expected
    puts "ok   #{name}: #{r.inspect[0, 100]}"
  else
    puts "FAIL #{name}: got #{r.inspect[0, 200]}, expected #{expected.inspect[0, 200]}"
  end
rescue Exception => e
  puts "FAIL #{name}: #{e.class}: #{e.message[0, 200]}"
  bt = e.backtrace
  if bt
    i = 0
    while i < 10 && i < bt.size
      puts "       #{bt[i]}"
      i += 1
    end
  end
end

probe("require rails") { require "rails"; Rails::VERSION::STRING }
probe("require action_controller/railtie") { require "action_controller/railtie"; true }
probe("define the application") do
  class SmokeApp < Rails::Application
    config.root = File.join(ENV["TMPDIR"] || "/tmp", "por-app")
    config.eager_load = false
    config.secret_key_base = "a" * 64
    config.logger = Logger.new(nil)
    config.hosts.clear
    config.active_support.cache_format_version = 7.1 if config.active_support.respond_to?(:cache_format_version=)
  end
  SmokeApp.name
end
probe("initialize!") do
  SmokeApp.initialize!
  Rails.application.class
end
probe("routes") do
  SmokeApp.routes.draw do
    root to: "home#index"
    get "/greet/:name" => "home#greet"
  end
  SmokeApp.routes.routes.size
end
probe("controller") do
  class HomeController < ActionController::Base
    def index
      render plain: "home"
    end

    def greet
      session[:visits] = (session[:visits] || 0) + 1
      render plain: "hi #{params[:name]} (#{session[:visits]})"
    end
  end
  HomeController.name
end
probe("middleware") { Rails.application.middleware.map(&:name).first(3) }
probe("GET /", [200, "home"]) do
  r = Rack::MockRequest.new(Rails.application).get("/")
  [r.status, r.body]
end
probe("GET /greet/bob, session across requests", ["hi bob (1)", "hi bob (2)"]) do
  m = Rack::MockRequest.new(Rails.application)
  r1 = m.get("/greet/bob")
  cookie = r1.headers["set-cookie"].to_s.split(";").first
  r2 = m.get("/greet/bob", "HTTP_COOKIE" => cookie)
  [r1.body, r2.body]
end
probe("404", 404) { Rack::MockRequest.new(Rails.application).get("/nope").status }
