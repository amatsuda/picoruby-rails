# Socket constants after `require "socket"`. picoruby-socket provides
# TCPSocket and friends but no Socket class; ipaddr.rb reads
# Socket::AF_INET and Socket::AF_INET6 at load time.
unless Object.const_defined?(:Socket)
  class Socket < (Object.const_defined?(:BasicSocket) ? BasicSocket : Object)
    AF_UNSPEC = 0
    AF_INET = 2
    AF_INET6 = RUBY_PLATFORM.include?("darwin") ? 30 : 10
    PF_UNSPEC = AF_UNSPEC
    PF_INET = AF_INET
    PF_INET6 = AF_INET6
    SOCK_STREAM = 1
    SOCK_DGRAM = 2
    module Constants
      AF_UNSPEC = Socket::AF_UNSPEC
      AF_INET = Socket::AF_INET
      AF_INET6 = Socket::AF_INET6
    end
  end
end
