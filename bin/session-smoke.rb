require "action_controller"
require "active_support/messages/rotation_configuration"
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
    while i < 8 && i < bt.size
      puts "       #{bt[i]}"
      i += 1
    end
  end
end

SECRET = "a" * 64
class CounterController < ActionController::Base
  def set
    cookies[:plain] = "p1"
    cookies.signed[:signed] = "s1"
    cookies.encrypted[:enc] = { value: { "n" => 1 } }
    session[:count] = 1
    flash[:notice] = "hello"
    render plain: "set"
  end

  def get
    session[:count] = (session[:count] || 0) + 1
    render plain: [cookies[:plain], cookies.signed[:signed], cookies.encrypted[:enc], session[:count], flash[:notice]].inspect
  end

  def reset
    reset_session
    render plain: session[:count].inspect
  end
end

ROUTES = ActionDispatch::Routing::RouteSet.new
ROUTES.draw do
  get "/set" => "counter#set"
  get "/get" => "counter#get"
  get "/reset" => "counter#reset"
end

KEYGEN = ActiveSupport::CachingKeyGenerator.new(ActiveSupport::KeyGenerator.new(SECRET, iterations: 1000, hash_digest_class: OpenSSL::Digest::SHA256))
ENV_CONFIG = {
  "action_dispatch.key_generator" => KEYGEN,
  "action_dispatch.secret_key_base" => SECRET,
  "action_dispatch.signed_cookie_salt" => "signed cookie",
  "action_dispatch.encrypted_cookie_salt" => "encrypted cookie",
  "action_dispatch.encrypted_signed_cookie_salt" => "signed encrypted cookie",
  "action_dispatch.authenticated_encrypted_cookie_salt" => "authenticated encrypted cookie",
  "action_dispatch.use_authenticated_cookie_encryption" => true,
  "action_dispatch.encrypted_cookie_cipher" => "aes-256-gcm",
  "action_dispatch.signed_cookie_digest" => "SHA256",
  "action_dispatch.cookies_serializer" => :json,
  "action_dispatch.cookies_digest" => "SHA256",
  "action_dispatch.use_cookies_with_metadata" => true,
  "action_dispatch.cookies_rotations" => ActiveSupport::Messages::RotationConfiguration.new,
}

APP = Rack::Builder.new do
  use ActionDispatch::Cookies
  use ActionDispatch::Session::CookieStore, key: "_app_session"
  use ActionDispatch::Flash
  run ROUTES
end.to_app

def request(path, cookie = nil)
  env = Rack::MockRequest.env_for(path)
  env.merge!(ENV_CONFIG)
  env["HTTP_COOKIE"] = cookie if cookie
  status, headers, body = APP.call(env)
  out = +""
  body.each { |s| out << s }
  set = headers["set-cookie"]
  set = set.join("\n") if set.is_a?(Array)
  [status, out, set]
end

# the Cookie header a browser sends back: the cookies it had, each replaced
# by a Set-Cookie of the same name
def jar(set_cookie, old = "")
  h = {}
  old.split("; ").each { |c| h[c.split("=").first] = c unless c.empty? }
  set_cookie.to_s.split("\n").each { |c| pair = c.split(";").first; h[pair.split("=").first] = pair }
  h.values.join("; ")
end

probe("KeyGenerator", 32) { KEYGEN.generate_key("signed cookie", 32).bytesize }
probe("set cookies, session and flash") do
  s, body, set = request("/set")
  JAR = jar(set)
  [s, body, JAR.split("; ").map { |c| c.split("=").first }.sort]
end
probe("signed cookie is tamper-evident", true) { JAR.include?("signed=") && !JAR.include?("signed=s1") }
probe("read them back", [200, %([\"p1\", \"s1\", {\"n\" => 1}, 2, \"hello\"])]) do
  s, body, set = request("/get", JAR)
  JAR2 = jar(set, JAR)
  [s, body]
end
probe("flash is gone, session counts on", [200, %([\"p1\", \"s1\", {\"n\" => 1}, 3, nil])]) { request("/get", JAR2)[0, 2] }
probe("a tampered signed cookie reads as nil", %([\"p1\", nil,)) { request("/get", JAR.sub(/signed=[^;]*/, "signed=bogus"))[1][0, 11] }
probe("reset_session", "nil") { request("/reset", JAR)[1] }
