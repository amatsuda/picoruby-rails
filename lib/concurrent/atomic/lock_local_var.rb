# Shadows concurrent-ruby's concurrent/atomic/lock_local_var.rb (the shim's
# lib/ precedes the gem on the load path). The gem's file resumes a Fiber
# inside Mutex#synchronize to learn whether locks are held per thread or per
# fiber. On PicoRuby's mruby-task that Fiber, resumed under the const_missing
# frame of an autoload with a timeslice already expired, kills the task
# (mruby/mruby#7747). The answer is known here: the shim's Mutex is owned
# by a fiber, as CRuby's is since 3.0, so a lock-local variable is a
# fiber-local one.
require 'concurrent/utility/engine'
require 'concurrent/atomic/fiber_local_var'
require 'concurrent/atomic/thread_local_var'

module Concurrent
  # @!visibility private
  def self.mutex_owned_per_thread?
    false
  end

  LockLocalVar = FiberLocalVar unless const_defined?(:LockLocalVar, false)
end
