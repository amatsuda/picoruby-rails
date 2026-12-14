# picoruby-etc's Etc reports the machine's processor count. Under por it
# says 1 until DRb over UNIX sockets exists: Rails parallelizes any test
# suite over 50 tests across that many forked workers, the host build
# answers true to Process.respond_to?(:fork), and the workers talk to the
# runner over DRb's UNIX socket server, which is not there yet. The rest
# of Etc (getlogin, getpwnam, getgrnam, uname) is the gem's own.
module Etc
  def self.nprocessors
    1
  end
end
