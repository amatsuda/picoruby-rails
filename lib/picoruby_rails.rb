# PicoRuby on Rails: compatibility shims that let CRuby libraries load on PicoRuby.
#
# Each file under picoruby_rails/ fills in one CRuby core or stdlib feature
# that PicoRuby lacks. Anything that turns out to be a genuine PicoRuby bug is
# fixed in PicoRuby instead and the shim is removed.
require "picoruby_rails/version"
# On CRuby, where an app that bundles this gem can require it, nothing to do:
# the shims are for PicoRuby.
return unless RUBY_ENGINE == "mruby"

module PicoRubyRails
  # VERSION: lib/picoruby_rails/version.rb
end

# PICORUBY_RAILS_TRACE=1 prints every require with a timestamp, to locate hangs.
if ENV["PICORUBY_RAILS_TRACE"]
  module Kernel
    alias __picoruby_rails_require require
    def require(name)
      t = Time.now.to_f
      $stderr.puts "require> #{name}"
      r = __picoruby_rails_require(name)
      $stderr.puts "require< #{name} (#{((Time.now.to_f - t) * 1000).round}ms)"
      r
    end
  end
end

require "picoruby_rails/module"
require "picoruby_rails/encoding"
require "picoruby_rails/unicode_normalize"
require "picoruby_rails/rubygems"
require "picoruby_rails/try_convert"
require "picoruby_rails/psych"

# Library-specific workarounds, applied right after the library loads.
# Each one stands in for a pending PicoRuby/mruby fix.
require "picoruby_rails/version"

module PicoRubyRails
  PATCHES = {
    # "gem/file" => "picoruby_rails/patches/name"
    "concurrent/utility/engine" => "picoruby_rails/patches/concurrent_engine",
    "rails/application/configuration" => "picoruby_rails/patches/erb_implementation",
    "rails/source_annotation_extractor" => "picoruby_rails/patches/source_annotation_extractor",
  }
end
module Kernel
  alias __picoruby_rails_require_before_patches require
  def require(name)
    Module.__picoruby_rails_require_enter(name) if Module.respond_to?(:__picoruby_rails_require_enter)
    completed = false
    begin
      r = __picoruby_rails_require_with_patches(name)
      completed = true
      r
    ensure
      Module.__picoruby_rails_require_leave(completed) if Module.respond_to?(:__picoruby_rails_require_leave)
    end
  end

  def __picoruby_rails_require_with_patches(name)
    r = __picoruby_rails_require_before_patches(name)
    # A patch applies once, after the library is in, whether this require
    # loaded it or a built-in gem had it from the start (socket).
    # require_relative hands require an absolute path, so match by suffix.
    keys = PicoRubyRails::PATCHES.keys
    i = 0
    while i < keys.size
      key = keys[i]
      if name == key || name.end_with?("/#{key}") || name.end_with?("/#{key}.rb")
        __picoruby_rails_require_before_patches(PicoRubyRails::PATCHES[key])
      end
      i += 1
    end
    r
  end
end
