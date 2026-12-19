# rake test:picoruby, or libexec/picoruby test/picoruby/puma.rb (PicoRuby only: puma itself loads on CRuby).
# A generated app's Gemfile has puma; on PicoRuby `require "puma"` is the
# stub in lib/puma.rb, and the "puma" Rackup handler is this repo's server.
require "bundler"
require "tmpdir"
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
end

probe("require puma", true) { require "puma" }
probe("Puma::Const::PUMA_VERSION is a String", true) { Puma::Const::PUMA_VERSION.is_a?(String) }
probe("Puma::Const::VERSION and CODE_NAME", true) { Puma::Const::VERSION == Puma::Const::PUMA_VERSION && Puma::Const::CODE_NAME.is_a?(String) }
probe("the puma Rackup handler is the PicoRuby server", true) do
  require "rackup"
  require "rackup/handler"
  Rackup::Handler.get("puma").equal?(Rackup::Handler.get("picoruby"))
end
probe("the default handler is still the PicoRuby server", true) do
  Rackup::Handler.default.equal?(Rackup::Handler.get("picoruby"))
end
probe("the PicoRuby handler serves with WEBrick", true) do
  Rackup::Handler.get("picoruby")
  defined?(Rackup::Handler::WEBrick) == "constant" && defined?(::WEBrick::HTTPServer) == "constant"
end
probe("Bundler.require with gem puma loads the stub", "constant") do
  dir = Dir.mktmpdir("picoruby_rails-puma")
  File.write(File.join(dir, "Gemfile"), "source 'https://rubygems.org'\ngem 'puma', '>= 7.1'\n")
  ENV["BUNDLE_GEMFILE"] = File.join(dir, "Gemfile")
  Bundler.instance_variable_set(:@dependencies, nil)
  Bundler.require
  defined?(Puma::Const)
end
