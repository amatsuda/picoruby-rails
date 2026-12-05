# ThreadGroup, which mruby-task-thread does not have (Thread#group is nil
# there): the Default group, add, list, enclose. A new thread is in Default
# until added elsewhere (CRuby puts it in its parent's group). WEBrick puts
# each connection's thread in a group of its own, timeout.rb asks whether
# the default group is enclosed. Shim until mruby-task-thread has it.
class ThreadGroup
  def initialize
    @threads = []
    @enclosed = false
  end

  # the threads of this group still alive
  def list
    threads = @threads
    out = []
    i = 0
    n = threads.size
    while i < n
      th = threads[i]
      out << th if th.alive?
      i += 1
    end
    out
  end

  def add(thread)
    raise ThreadError, "can't move to the enclosed thread group" if @enclosed
    from = thread.group
    raise ThreadError, "can't move from the enclosed thread group" if from && from.enclosed?
    from.__por_remove(thread) if from
    @threads << thread
    thread.__por_group = self
    self
  end

  def enclose
    @enclosed = true
    self
  end

  def enclosed?
    @enclosed
  end

  def __por_remove(thread)
    @threads.delete(thread)
  end

  Default = new
end

class Thread
  # the group, Default unless added to another; nil once the thread ended
  def group
    return nil unless alive?
    @__por_group || ThreadGroup::Default
  end

  def __por_group=(group)
    @__por_group = group
  end
end
