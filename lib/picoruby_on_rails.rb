# PicoRuby on Rails: compatibility shims that let CRuby libraries load on PicoRuby.
#
# Each file under picoruby_on_rails/ fills in one CRuby core or stdlib feature
# that PicoRuby lacks. Anything that turns out to be a genuine PicoRuby bug is
# fixed in PicoRuby instead and the shim is removed; see notes/findings.md.
module PicoRubyOnRails
  VERSION = "0.0.1"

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

require "picoruby_on_rails/kernel"
require "picoruby_on_rails/caller_locations"
require "picoruby_on_rails/module"
require "picoruby_on_rails/symbol"
require "picoruby_on_rails/module_compare"
require "picoruby_on_rails/file"
require "picoruby_on_rails/toplevel_binding" unless Object.const_defined?(:TOPLEVEL_BINDING)
require "picoruby_on_rails/warning" unless Object.const_defined?(:Warning)
require "picoruby_on_rails/array" unless (Enumerator === [].sort_by! rescue false)
require "picoruby_on_rails/encoding"
require "picoruby_on_rails/weak_map"
require "picoruby_on_rails/method_reflection"
require "picoruby_on_rails/time"
require "picoruby_on_rails/rational"
require "picoruby_on_rails/unicode_normalize"
require "picoruby_on_rails/dir"
require "picoruby_on_rails/fnmatch"
require "picoruby_on_rails/io_class"
require "picoruby_on_rails/system" if Object.const_defined?(:Process) && IO.respond_to?(:popen)
require "picoruby_on_rails/file_test" if Object.const_defined?(:File) && File.const_defined?(:Stat)
require "picoruby_on_rails/file_path"
require "picoruby_on_rails/rubygems" unless Object.const_defined?(:Gem)
require "picoruby_on_rails/conversions" unless (Integer("x", exception: false) rescue true).nil?
# include must call append_features for ActiveSupport::Concern to work
require "picoruby_on_rails/module_hooks" unless (Module.new { def self.append_features(b); $__por_af = true; super; end }.then { |m| Class.new { include m } }; $__por_af)
# Only shim what the build really lacks, so a PicoRuby that gains a feature
# keeps its own implementation.
# Threads run on mruby-task where the build has it (the host VM does);
# without it they run their block at once
unless Object.const_defined?(:Mutex)
  require Object.const_defined?(:Task) && Task.respond_to?(:current) ? "picoruby_on_rails/thread" : "picoruby_on_rails/thread_sync"
end
require "picoruby_on_rails/set" unless Object.const_defined?(:Set)
require "picoruby_on_rails/set_ext"
require "picoruby_on_rails/try_convert"
require "picoruby_on_rails/env" unless ENV.respond_to?(:to_h)
require "picoruby_on_rails/string"
require "picoruby_on_rails/random" if Object.const_defined?(:Random)
require "picoruby_on_rails/fiber_storage" if Object.const_defined?(:Fiber)
require "picoruby_on_rails/const_get" unless (Object.const_get(:Object, false) rescue false)
require "picoruby_on_rails/set_copy" if (Set.new.dup.add(1) rescue true) == true
require(Thread.respond_to?(:__por_set_main) ? "picoruby_on_rails/monitor" : "picoruby_on_rails/monitor_sync") unless Object.const_defined?(:Monitor)
require "picoruby_on_rails/class_eval" unless (Module.new.class_eval("1") rescue false)
require "picoruby_on_rails/autoload" unless Module.method_defined?(:autoload)
require "picoruby_on_rails/process" unless Object.const_defined?(:Process)

# Library-specific workarounds, applied right after the library loads.
# Each one stands in for a pending PicoRuby/mruby fix named in notes/patches.
module PicoRubyOnRails
  PATCHES = {
    # "gem/file" => "picoruby_on_rails/patches/name"
    "concurrent/utility/engine" => "picoruby_on_rails/patches/concurrent_engine",
    "rackup/handler" => "picoruby_on_rails/patches/rackup_handler",
    "rails/app_loader" => "picoruby_on_rails/patches/app_loader",
    "socket" => "picoruby_on_rails/patches/socket",
    "sqlite3" => "picoruby_on_rails/patches/sqlite3",
    "action_view/helpers/capture_helper" => "picoruby_on_rails/patches/capture_helper",
    "action_view/helpers/tags/base" => "picoruby_on_rails/patches/tags_base",
    "rails/application/configuration" => "picoruby_on_rails/patches/erb_implementation",
    "rails/source_annotation_extractor" => "picoruby_on_rails/patches/source_annotation_extractor",
  }

  # Built-in PicoRuby gems that share a name with a CRuby library on
  # $LOAD_PATH but not its API. `require` takes the file for these instead
  # of the built-in: picoruby-logger's Logger has no Formatter, Severity,
  # #add or #formatter=, which Rails and the logger gem's own subclasses use.
  # picoruby-uri has URI.parse but no URI::DEFAULT_PARSER, URI::RFC2396_Parser
  # or the generic URI classes Rack and Action Dispatch use.
  # picoruby-drb's DRb has neither the drb gem's API nor its error classes
  # (DRbError < StandardError there, RuntimeError in the gem).
  PREFER_FILE = ["logger", "yaml", "psych", "uri", "drb"]
  PREFERRED_LOADED = {}

  # A built-in that defines a constant at boot which the library's file
  # defines differently (a class with another superclass): the constant
  # goes the first time the library, or a file of it, is required.
  BUILTIN_CONSTANTS = {}
  BUILTIN_CONSTANTS["drb"] = :DRb if Object.const_defined?(:DRb)

  # Files that cannot load on this build, required by code that does
  # without them elsewhere: drb/unix needs UNIX sockets, which PicoRuby
  # lacks; Active Support's test parallelization requires it except on
  # Windows, and uses it only to run tests in parallel (over fork).
  # `require` answers false for these, as on a platform that skips them.
  UNAVAILABLE = {}
  UNAVAILABLE["drb/unix"] = true unless Object.const_defined?(:UNIXServer)

  def self.drop_builtin_constant(name)
    lib = name.split("/").first
    const = BUILTIN_CONSTANTS.delete(lib)
    Object.__send__(:remove_const, const) if const && Object.const_defined?(const)
  end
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
    return false if PicoRubyOnRails::UNAVAILABLE[name]
    PicoRubyOnRails.drop_builtin_constant(name) unless PicoRubyOnRails::BUILTIN_CONSTANTS.empty?
    if PicoRubyOnRails::PREFER_FILE.include?(name)
      # a built-in gem may already count as required; the file loads once
      if PicoRubyOnRails::PREFERRED_LOADED[name]
        r = false
      else
        PicoRubyOnRails::PREFERRED_LOADED[name] = true
        $LOADED_FEATURES << name unless $LOADED_FEATURES.include?(name)
        r = respond_to?(:__require_file, true) ? __require_file(name) : require_file(name)
      end
    else
      r = __por_require_before_patches(name)
    end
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
