# IO.select that lets the other threads run. mruby-io's blocks in C: with
# no timeout it restarts on the VM's tick signal and holds every task until
# a descriptor is ready (a server's accept loop then starves the thread it
# just started for the last connection), and with a timeout it is cut
# short by the tick and answers an empty [[], [], []]. This one probes with
# no timeout and sleeps between probes, so a wait is a chain of short task
# switches and the deadline is kept here. Shim until mruby-task-thread does
# the same (the gem that already makes Kernel#sleep cooperative).
class IO
  class << self
    alias __por_select select

    def select(read = nil, write = nil, except = nil, timeout = nil)
      limit = timeout ? (timeout * 1000).to_i : nil
      start = Task.tick
      while true
        ready = __por_select(read, write, except, 0)
        return ready if ready && (!ready[0].empty? || !ready[1].empty? || !ready[2].empty?)
        return nil if limit && Task.tick - start >= limit
        sleep_ms 10
      end
    end
  end
end
