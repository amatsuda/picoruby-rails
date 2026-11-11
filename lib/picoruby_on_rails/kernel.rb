module PicoRubyOnRails
  # the blocks Kernel#at_exit was given, run last first
  AT_EXIT = []

  # Runs the at_exit hooks once the program is over, `error` being what
  # ended it (nil, a SystemExit, or what was raised), and answers what
  # ends the process now: a hook may register more hooks, which run in
  # turn, and its `exit` sets the status. An error in a hook is reported
  # there, the rest still run, and the answer is then false: exit 1,
  # nothing left to report.
  def self.run_at_exit(error)
    hooks = AT_EXIT
    while (hook = hooks.pop)
      begin
        hook.call
      rescue SystemExit => e
        error = e
      rescue Exception => e
        bt = e.backtrace || []
        $stderr.puts "#{bt[0]}: #{e.message} (#{e.class})"
        i = 1
        while i < bt.size
          $stderr.puts "\tfrom #{bt[i]}"
          i += 1
        end
        error = false
      end
    end
    error
  end
end

module Kernel
  # picoruby-require documents require_relative but the mruby build lacks it.
  unless method_defined?(:require_relative)
    def require_relative(path)
      from = caller[0].to_s.split(":")[0]
      require File.expand_path(path, File.dirname(from))
    end
  end

  # at_exit: the hooks are kept here, and bin/por runs them when the
  # program is over (PicoRubyOnRails.run_at_exit), as CRuby does: minitest
  # runs the tests from one. This takes the place of mruby-exit's at_exit,
  # which runs its blocks as the state is closed, and the picoruby command
  # does not close it.
  def at_exit(&block)
    raise ArgumentError, "called without a block" unless block
    PicoRubyOnRails::AT_EXIT << block
    block
  end

  unless method_defined?(:__dir__)
    def __dir__
      File.dirname(caller[0].to_s.split(":")[0])
    end
  end
end
