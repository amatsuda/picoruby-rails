# Timeout without a timer thread: the block simply runs to completion.
# Shim. CRuby's timeout.rb would run over mruby-task-thread (a watcher
# thread, Thread#raise) but adds its watcher to ThreadGroup::Default after
# asking watcher.group.enclosed?, and mruby-task-thread has no ThreadGroup
# (Thread#group is nil). Once it does, this file goes and CRuby's loads
# from the stdlib directory on the load path.
module Timeout
  class Error < RuntimeError; end
  class ExitException < Exception; end

  def self.timeout(sec, klass = nil, message = nil)
    yield sec
  end

  def timeout(*args, &block)
    Timeout.timeout(*args, &block)
  end
end
