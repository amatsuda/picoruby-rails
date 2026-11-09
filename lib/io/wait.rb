# io/wait: a C extension in CRuby; here over IO.select. DRb requires it,
# and Rails' test parallelization loads DRb.
class IO
  unless method_defined?(:wait_readable)
    def wait_readable(timeout = nil)
      IO.select([self], nil, nil, timeout) ? self : nil
    end
  end

  unless method_defined?(:wait_writable)
    def wait_writable(timeout = nil)
      IO.select(nil, [self], nil, timeout) ? self : nil
    end
  end

  unless method_defined?(:wait_priority)
    def wait_priority(timeout = nil)
      IO.select(nil, nil, [self], timeout) ? self : nil
    end
  end

  unless method_defined?(:wait)
    # wait(timeout = nil) waits to read and answers self; wait(events,
    # timeout) answers the events that are ready, out of IO::READABLE (1),
    # IO::PRIORITY (2) and IO::WRITABLE (4)
    def wait(*args)
      return wait_readable(args[0]) unless args.size == 2
      events, timeout = args
      r = events & 1 != 0 ? [self] : nil
      e = events & 2 != 0 ? [self] : nil
      w = events & 4 != 0 ? [self] : nil
      res = IO.select(r, w, e, timeout)
      return nil unless res
      ready = 0
      ready |= 1 unless res[0].empty?
      ready |= 4 unless res[1].empty?
      ready |= 2 unless res[2].empty?
      ready
    end
  end
end
