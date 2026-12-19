require_relative "lib/picoruby_on_rails/version"

Gem::Specification.new do |s|
  s.name = "picoruby-on-rails"
  s.version = PicoRubyOnRails::VERSION
  s.summary = "Run a Rails app on PicoRuby"
  s.description = "prails runs a Rails app's rails command on an installed PicoRuby host build, " \
                  "with the shims CRuby libraries need there; inert when the app runs on CRuby."
  s.authors = ["Akira Matsuda"]
  s.license = "MIT"
  s.homepage = "https://github.com/amatsuda/picoruby-on-rails"

  s.files = Dir["lib/**/*", "libexec/*", "exe/*"] + %w[README.md LICENSE]
  s.require_paths = ["lib"]
  s.bindir = "exe"
  s.executables = ["prails"]
  s.required_ruby_version = ">= 3.2"

  # the floor of what the shims are tested against: edge Rails
  s.add_dependency "railties", ">= 8.2.0.alpha"
  # the server of `rails server` on PicoRuby (lib/rackup/handler/picoruby.rb)
  s.add_dependency "webrick"

  s.add_development_dependency "minitest"
  # the real puma, for the test that the stand-in hands over to it on CRuby
  s.add_development_dependency "puma"
  s.add_development_dependency "rake"
end
