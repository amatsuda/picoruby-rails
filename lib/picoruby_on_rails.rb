# PicoRuby on Rails: compatibility shims that let CRuby libraries load on PicoRuby.
#
# Each file under picoruby_on_rails/ fills in one CRuby core or stdlib feature
# that PicoRuby lacks. Anything that turns out to be a genuine PicoRuby bug is
# fixed in PicoRuby instead and the shim is removed; see notes/findings.md.
require "picoruby_on_rails/version"
# On CRuby, where an app that bundles this gem can require it, nothing to do:
# the shims are for PicoRuby.
return unless RUBY_ENGINE == "mruby"

module PicoRubyOnRails
  # VERSION: lib/picoruby_on_rails/version.rb

  # Run a block and print a CRuby-style error report instead of PicoRuby's.
  def self.try
    yield
    puts "LOADED"
  rescue Exception => e
    puts "ERR #{e.class}: #{e.message}"
    bt = e.backtrace
    i = 0
    while bt && i < 8 && i < bt.size
      puts "  from #{bt[i]}"
      i += 1
    end
  end
end

# POR_TRACE=1 prints every require with a timestamp, to locate hangs.
if ENV["POR_TRACE"]
  module Kernel
    alias __por_require require
    def require(name)
      t = Time.now.to_f
      $stderr.puts "require> #{name}"
      r = __por_require(name)
      $stderr.puts "require< #{name} (#{((Time.now.to_f - t) * 1000).round}ms)"
      r
    end
  end
end

require "picoruby_on_rails/module"
require "picoruby_on_rails/encoding"
require "picoruby_on_rails/unicode_normalize"
require "picoruby_on_rails/rubygems"
require "picoruby_on_rails/try_convert"
require "picoruby_on_rails/psych"

# Library-specific workarounds, applied right after the library loads.
# Each one stands in for a pending PicoRuby/mruby fix named in notes/patches.
require "picoruby_on_rails/version"

module PicoRubyOnRails
  PATCHES = {
    # "gem/file" => "picoruby_on_rails/patches/name"
    "concurrent/utility/engine" => "picoruby_on_rails/patches/concurrent_engine",
    "rails/application/configuration" => "picoruby_on_rails/patches/erb_implementation",
    "rails/source_annotation_extractor" => "picoruby_on_rails/patches/source_annotation_extractor",
  }
end
module Kernel
  alias __por_require_before_patches require
  def require(name)
    Module.__por_require_enter(name) if Module.respond_to?(:__por_require_enter)
    completed = false
    begin
      r = __por_require_with_patches(name)
      completed = true
      r
    ensure
      Module.__por_require_leave(completed) if Module.respond_to?(:__por_require_leave)
    end
  end

  def __por_require_with_patches(name)
    r = __por_require_before_patches(name)
    # A patch applies once, after the library is in, whether this require
    # loaded it or a built-in gem had it from the start (socket).
    # require_relative hands require an absolute path, so match by suffix.
    keys = PicoRubyOnRails::PATCHES.keys
    i = 0
    while i < keys.size
      key = keys[i]
      if name == key || name.end_with?("/#{key}") || name.end_with?("/#{key}.rb")
        __por_require_before_patches(PicoRubyOnRails::PATCHES[key])
      end
      i += 1
    end
    r
  end
end
