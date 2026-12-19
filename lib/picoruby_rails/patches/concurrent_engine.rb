# Concurrent.on_cruby? after `require "concurrent/utility/engine"`.
# concurrent-ruby picks its CRuby paths for plain Hash/Array collections,
# a Concurrent::Map that locks writes only, and ivars without barriers,
# because the GVL lets one thread run at a time and switches between Ruby
# operations, never inside a C method. mruby-task schedules the same way: a
# task is preempted at an opcode boundary and a Hash or Array method runs
# whole. On any other engine the gem falls back to a Map that locks every
# read with a non-reentrant Mutex, and a default proc that writes to the
# map (I18n's caches) deadlocks on its own lock.
if RUBY_ENGINE == "mruby" && Object.const_defined?(:Task)
  module Concurrent
    module Utility
      module EngineDetector
        def on_cruby?
          true
        end
      end
    end
  end
end
