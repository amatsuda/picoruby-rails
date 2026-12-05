# io/nonblock. Shim: CRuby's is a C extension (IO#nonblock, nonblock=,
# nonblock?). PicoRuby's sockets accept and read without blocking through
# accept_nonblock and read_nonblock, so there is nothing to switch; this
# file lets the require succeed, and code that asks respond_to?(:nonblock=)
# first, as WEBrick does, skips the call.
