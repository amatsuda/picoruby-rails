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

  unless method_defined?(:at_exit)
    def at_exit(&block)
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
