# Kernel#raise with a backtrace as its third argument: CRuby's
# raise(exception, message, backtrace), which the drb gem uses to re-raise
# every connection failure (raise(DRbConnError, $!.message, $!.backtrace)).
# mruby's raise took two arguments and refused the call; it takes the
# third from mruby/mruby#8045. Until then every raise passes
# through this method, which costs a frame in each backtrace ("in raise").
__por_raise_takes_backtrace = begin
  raise RuntimeError, "probe", ["probe:1"]
rescue ArgumentError
  false
rescue RuntimeError => e
  e.backtrace == ["probe:1"]
end
unless __por_raise_takes_backtrace
  module Kernel
    alias __por_raise raise

    def raise(*args)
      if 3 == args.size
        exc = args[0]
        exc = exc.exception(args[1])
        exc.set_backtrace(args[2]) if args[2]
        __por_raise(exc)
      else
        __por_raise(*args)
      end
    end
  end
end
