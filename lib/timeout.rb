# Timeout without a timer thread. Shim: PicoRuby has no Thread, so the block
# simply runs to completion.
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
