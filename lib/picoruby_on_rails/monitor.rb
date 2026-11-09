# Monitor and MonitorMixin as CRuby's monitor.rb has them: a reentrant lock
# over Mutex, owned by a fiber as in CRuby, with conditions that release
# every level of the lock while they wait.
class Monitor
  def initialize
    @mon_mutex = Mutex.new
    @mon_owner = nil
    @mon_count = 0
  end

  def enter
    me = Fiber.current
    if @mon_owner.equal?(me)
      @mon_count += 1
    else
      @mon_mutex.lock
      @mon_owner = me
      @mon_count = 1
    end
    nil
  end
  alias mon_enter enter

  def try_enter
    me = Fiber.current
    if @mon_owner.equal?(me)
      @mon_count += 1
      return true
    end
    return false unless @mon_mutex.try_lock
    @mon_owner = me
    @mon_count = 1
    true
  end
  alias try_mon_enter try_enter
  alias mon_try_enter try_enter

  def exit
    mon_check_owner
    @mon_count -= 1
    if @mon_count == 0
      @mon_owner = nil
      @mon_mutex.unlock
    end
    nil
  end
  alias mon_exit exit

  def synchronize
    enter
    begin
      yield
    ensure
      self.exit
    end
  end
  alias mon_synchronize synchronize

  def mon_locked?
    !@mon_owner.nil?
  end

  def mon_owned?
    @mon_owner.equal?(Fiber.current)
  end

  def mon_check_owner
    raise ThreadError, "current thread not owner" unless @mon_owner.equal?(Fiber.current)
  end

  def new_cond
    MonitorMixin::ConditionVariable.new(self)
  end

  # give up every level of the lock while waiting, then take them back
  def wait_for_cond(cond, timeout)
    count = @mon_count
    me = @mon_owner
    @mon_owner = nil
    @mon_count = 0
    begin
      cond.wait(@mon_mutex, timeout)
    ensure
      @mon_owner = me
      @mon_count = count
    end
    true
  end
end

module MonitorMixin
  class ConditionVariable
    def initialize(monitor)
      @monitor = monitor
      @cond = ::ConditionVariable.new
    end

    def wait(timeout = nil)
      @monitor.mon_check_owner
      @monitor.wait_for_cond(@cond, timeout)
    end

    def wait_while
      while yield
        wait
      end
    end

    def wait_until
      until yield
        wait
      end
    end

    def signal
      @monitor.mon_check_owner
      @cond.signal
    end

    def broadcast
      @monitor.mon_check_owner
      @cond.broadcast
    end
  end

  def self.extend_object(obj)
    super
    obj.__send__(:mon_initialize)
  end

  def initialize(*args, **kw, &block)
    super
    mon_initialize
  end

  def mon_initialize(*)
    @mon_data = ::Monitor.new
  end

  # an object whose initialize does not reach MonitorMixin#initialize still
  # gets its monitor on first use
  def __por_mon_data
    @mon_data ||= ::Monitor.new
  end

  def mon_enter; __por_mon_data.enter; end
  def mon_exit; __por_mon_data.exit; end
  def mon_try_enter; __por_mon_data.try_enter; end
  alias try_mon_enter mon_try_enter
  def mon_locked?; __por_mon_data.mon_locked?; end
  def mon_owned?; __por_mon_data.mon_owned?; end
  def mon_check_owner; __por_mon_data.mon_check_owner; end

  def mon_synchronize(&block)
    __por_mon_data.synchronize(&block)
  end
  alias synchronize mon_synchronize

  def new_cond
    ::MonitorMixin::ConditionVariable.new(__por_mon_data)
  end
end
