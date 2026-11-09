# require "bundler/setup": the mocked Bundler (lib/bundler.rb) reads the
# Gemfile; the load path is bin/por's.
require "bundler"
Bundler.setup
