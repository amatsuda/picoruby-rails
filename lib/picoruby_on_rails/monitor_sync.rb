# Monitor for thread_sync.rb, one thread of execution: entering never
# blocks. A condition that says to wait could never be signalled, so
# wait_while and wait_until raise instead of hanging (CRuby would deadlock).
class Monitor < Mutex
  def mon_enter; end
  def mon_exit; end
  def mon_synchronize; yield; end
  def mon_locked?; false; end
  def mon_owned?; false; end
  def new_cond; MonitorMixin::ConditionVariable.new; end
end

module MonitorMixin
  class ConditionVariable
    def wait(*); end
    def signal; end
    def broadcast; end

    def wait_while
      raise ThreadError, "deadlock: no other thread can signal this condition" if yield
    end

    def wait_until
      raise ThreadError, "deadlock: no other thread can signal this condition" unless yield
    end
  end
  def mon_initialize; end
  def synchronize; yield; end
  def mon_synchronize; yield; end
  def mon_enter; end
  def mon_exit; end
  def mon_locked?; false; end
  def mon_owned?; false; end
  def new_cond; ConditionVariable.new; end
end
