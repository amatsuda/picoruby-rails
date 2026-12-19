# Bootsnap, as no-ops. Its caches are compiled-file and load-path caches
# for CRuby (RubyVM::InstructionSequence, a C extension); PicoRuby has
# neither, and an app that sets it up boots the same without it.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
module Bootsnap
  VERSION = "0.0.0-por"

  def self.setup(**_opts); end
  def self.default_setup; end
  def self.instrumentation=(_callback); end
  def self.logger=(_logger); end
  def self.log!; end
  def self.unload_cache!; end
  def self.absolute_path?(path) = path.start_with?("/")
end
