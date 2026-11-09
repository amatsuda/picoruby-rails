require "action_controller"
NOTHING = Object.new
def probe(name, expected = NOTHING)
  r = yield
  if expected.equal?(NOTHING) || r == expected
    puts "ok   #{name}: #{r.inspect[0, 80]}"
  else
    puts "FAIL #{name}: got #{r.inspect[0, 80]}, expected #{expected.inspect[0, 80]}"
  end
rescue Exception => e
  puts "FAIL #{name}: #{e.class}: #{e.message[0, 200]}"
  bt = e.backtrace
  if bt
    i = 0
    while i < 8 && i < bt.size
      puts "       #{bt[i]}"
      i += 1
    end
  end
end

# [status, a header, the body] for a request through ROUTES
def request(method, path, params = nil, header = "content-type")
  opts = { method: method }
  opts[:params] = params if params
  env = Rack::MockRequest.env_for(path, opts)
  status, headers, body = ROUTES.call(env)
  out = +""
  body.each { |s| out << s }
  body.close if body.respond_to?(:close)
  [status, headers[header], out]
end

probe("ActionPack::VERSION") { ActionPack::VERSION::STRING }
probe("ActionController::API") { ActionController::API }
probe("ActionController::Base") { ActionController::Base }
probe("define API controller") do
  class PingController < ActionController::API
    def index
      render plain: "pong"
    end

    def show
      render plain: "#{params[:id]} #{params[:x]}"
    end

    def json
      render json: { a: 1, b: [true, nil] }
    end

    def create
      render plain: "created #{params[:name]}", status: :created
    end

    def away
      redirect_to "/ping"
    end

    def head_only
      head :no_content
    end
  end
  PingController.name
end
probe("define Base controller") do
  class PagesController < ActionController::Base
    def home
      render plain: "home"
    end
  end
  PagesController.name
end
probe("RouteSet#draw") do
  ROUTES = ActionDispatch::Routing::RouteSet.new
  ROUTES.draw do
    get "/ping" => "ping#index", as: :ping
    get "/ping/json" => "ping#json"
    get "/ping/away" => "ping#away"
    get "/ping/none" => "ping#head_only"
    get "/ping/:id" => "ping#show", as: :ping_item
    post "/ping" => "ping#create"
    get "/home" => "pages#home"
  end
  ROUTES.routes.size
end
probe("url helper", "/ping/7") { ROUTES.url_helpers.ping_item_path(7) }
probe("GET plain", [200, "text/plain; charset=utf-8", "pong"]) { request("GET", "/ping") }
probe("GET path and query params", [200, "text/plain; charset=utf-8", "42 1"]) { request("GET", "/ping/42?x=1") }
probe("GET json", [200, "application/json; charset=utf-8", '{"a":1,"b":[true,null]}']) { request("GET", "/ping/json") }
probe("POST form params", [201, "text/plain; charset=utf-8", "created bob"]) { request("POST", "/ping", { "name" => "bob" }) }
probe("redirect", [302, "http://example.org/ping"]) { r = request("GET", "/ping/away", nil, "location"); r[0, 2] }
probe("head :no_content", 204) { request("GET", "/ping/none")[0] }
probe("unknown path", 404) { request("GET", "/nowhere")[0] }
probe("Base controller", [200, "text/plain; charset=utf-8", "home"]) { request("GET", "/home") }
