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

# SystemExit#success?: mruby-exit has #status only
if Object.const_defined?(:SystemExit) && !SystemExit.method_defined?(:success?)
  class SystemExit
    def success?
      status == 0
    end
  end
end

module Kernel
  # PicoRuby has no Kernel#warn.
  unless method_defined?(:warn)
    def warn(*msgs, **_opts)
      i = 0
      while i < msgs.size
        $stderr.puts msgs[i]
        i += 1
      end
      nil
    end
  end

  # picoruby-require documents require_relative but the mruby build lacks it.
  unless method_defined?(:require_relative)
    def require_relative(path)
      from = caller[0].to_s.split(":")[0]
      require File.expand_path(path, File.dirname(from))
    end
  end

  # No catch/throw without mruby-catch; this placeholder does not unwind.
  # mruby-catch defines catch as a private module function, which
  # method_defined? does not see.
  unless method_defined?(:catch) || private_method_defined?(:catch)
    def catch(tag = Object.new)
      yield tag
    end
  end

  # at_exit: PicoRuby has none. The hooks are kept here, and bin/por runs
  # them when the program is over (PicoRubyOnRails.run_at_exit), as CRuby
  # does: minitest runs the tests from one.
  unless method_defined?(:at_exit) || private_method_defined?(:at_exit)
    def at_exit(&block)
      raise ArgumentError, "called without a block" unless block
      PicoRubyOnRails::AT_EXIT << block
      block
    end
  end

  unless method_defined?(:__dir__)
    def __dir__
      File.dirname(caller[0].to_s.split(":")[0])
    end
  end

  unless method_defined?(:pp)
    def pp(*args)
      i = 0
      while i < args.size
        p args[i]
        i += 1
      end
      args.size <= 1 ? args[0] : args
    end
  end
end

# mruby keeps no cause on an exception: it does not track the exception
# being rescued when another is raised. Nil is what CRuby answers for an
# exception raised outside a rescue clause, and what error reporters expect.
# Candidate for mruby (needs the VM to remember the handled exception).
class Exception
  def cause
    nil
  end unless method_defined?(:cause)
end

# mruby keeps no receiver on a NameError. CRuby raises ArgumentError when
# an error has none, and Active Support's NameError#missing_name falls back
# to the message then. Candidate for mruby.
unless NameError.method_defined?(:receiver)
  class NameError
    def receiver
      raise ArgumentError, "no receiver is available"
    end
  end
end
