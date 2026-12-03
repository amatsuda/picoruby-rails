# Thread, Mutex, ConditionVariable and Queue over mruby-task. Each Thread
# runs its block in a Task, and the main script is itself a Task, so threads
# take turns the way CRuby's do under the GVL: at sleep, at a blocking pop or
# join, and when a timeslice runs out.
#
# What differs from CRuby:
# - A task cannot switch while a C frame sits between it and the scheduler
#   (a sort block, const_missing, Class.new { }). Blocking there on another
#   thread raises ThreadError instead of waiting.
# - Thread#raise is not supported: a Task cannot have an exception injected.
#   Thread#kill ends the task without running its ensure clauses.
# - The main script ending does not end the process while tasks remain, so
#   a watchdog task kills the remaining threads once the main task is done.
class ThreadError < StandardError; end

class Thread
  # Task => Thread, for Thread.current
  @by_task = {}
  @main = nil
  @watchdog = nil
  @report_on_exception = true
  @abort_on_exception = false

  class << self
    attr_accessor :report_on_exception, :abort_on_exception

    def __por_by_task
      @by_task
    end

    def current
      task = Task.current
      @by_task[task] || __por_adopt(task)
    end

    def main
      @main
    end

    # a Task that was not started by Thread.new (the main script, or a raw
    # Task.new) still answers to Thread.current
    def __por_adopt(task)
      th = allocate
      th.__send__(:__por_init, task)
      @by_task[task] = th
      th
    end

    def __por_set_main
      @main = __por_adopt(Task.current)
    end

    def __por_watch
      return if @watchdog
      main_task = @main.__por_task
      @watchdog = Task.new(name: "Thread watchdog", priority: 0) do
        while main_task.status != :DORMANT
          sleep 0.05
        end
        Thread.__por_kill_all
      end
    end

    def __por_kill_all
      threads = @by_task.values
      main = @main
      i = 0
      n = threads.size
      while i < n
        th = threads[i]
        th.kill unless th.equal?(main)
        i += 1
      end
    end

    # Wait a moment for another thread to make progress
    def __por_pass
      Task.pass
    rescue RuntimeError => e
      raise unless e.message.include?("C function boundary")
      raise ThreadError, "deadlock: cannot wait for another thread from inside a C call (#{e.message})"
    end

    def pass
      Task.pass
      nil
    rescue RuntimeError
      # inside a C call the task cannot switch; passing is a no-op there
      nil
    end

    def list
      out = []
      threads = @by_task.values
      i = 0
      n = threads.size
      while i < n
        out << threads[i] if threads[i].alive?
        i += 1
      end
      out
    end

    def stop
      sleep
    end

    def exit
      current.kill
    end
    alias kill exit

    def handle_interrupt(*)
      yield
    end

    def pending_interrupt?(*)
      false
    end

    def start(*args, &block)
      new(*args, &block)
    end
    alias fork start
  end

  # Thread#raise below is the CRuby API, so the methods of this class raise
  # with Kernel.raise.
  def initialize(*args, &block)
    Kernel.raise ThreadError, "must be called with a block" unless block
    __por_init(nil)
    @report_on_exception = Thread.report_on_exception
    @abort_on_exception = Thread.abort_on_exception
    # a new thread starts from a copy of the creating fiber's storage
    storage = Fiber.respond_to?(:__por_storage) ? Fiber.__por_storage.dup : nil
    th = self
    task = Task.new { th.__send__(:__por_run, args, block, storage) }
    # Registered now, not when the task first runs: a thread the main script
    # never yields to is still unstarted when main ends, and the watchdog
    # must find it to kill it, or it runs on alone and the process never exits
    @task = task
    Thread.__por_by_task[task] = self
    Thread.__por_watch
  end

  def __por_init(task)
    @task = task
    @locals = {}
    @vars = {}
    @value = nil
    @exception = nil
    @done = false
    @killed = false
    @name = nil
  end

  def __por_task
    @task
  end

  def __por_run(args, block, storage)
    task = Task.current
    @task = task
    Thread.__por_by_task[task] = self
    Fiber.current.storage = storage if storage
    begin
      @value = block.call(*args)
    rescue Exception => e
      @exception = e
      __por_report(e) if @report_on_exception
    ensure
      @done = true
      Thread.__por_by_task.delete(task)
    end
  end

  def __por_report(e)
    $stderr.puts "#{inspect} terminated with exception (report_on_exception is true):"
    bt = e.backtrace
    $stderr.puts "#{bt && bt[0] ? "#{bt[0]}: " : ""}#{e.message} (#{e.class})"
    i = 1
    while bt && i < bt.size
      $stderr.puts "\tfrom #{bt[i]}"
      i += 1
    end
  end

  def __por_done?
    return true if @done
    task = @task
    # a thread that has not reached its block yet has no task
    return false unless task
    # a Task can end without our ensure running (Task#terminate)
    if task.status == :DORMANT && !equal?(Thread.main)
      @done = true
      Thread.__por_by_task.delete(task)
    end
    @done
  end

  def join(limit = nil)
    unless __por_done?
      Kernel.raise ThreadError, "Target thread must not be current thread" if equal?(Thread.current)
      Kernel.raise ThreadError, "Target thread must not be main thread" if equal?(Thread.main)
      if limit
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + limit
        until __por_done?
          return nil if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          sleep 0.001
        end
      else
        Thread.__por_pass until @task
        begin
          @task.join
        rescue RuntimeError => e
          Kernel.raise e unless e.message.include?("C function boundary")
          Kernel.raise ThreadError, "deadlock: cannot join a thread from inside a C call (#{e.message})"
        end
        __por_done?
      end
    end
    Kernel.raise @exception if @exception
    self
  end

  def value
    join
    @value
  end

  def alive?
    !__por_done?
  end

  def stop?
    !alive? || status == "sleep"
  end

  def status
    if __por_done?
      @exception && !@killed ? nil : false
    elsif equal?(Thread.current)
      "run"
    else
      task = @task
      s = task ? task.status : :READY
      s == :WAITING || s == :SUSPENDED ? "sleep" : "run"
    end
  end

  def kill
    return self if __por_done?
    Kernel.raise ThreadError, "can't kill the main thread" if equal?(Thread.main)
    @killed = true
    @done = true
    task = @task
    if task
      Thread.__por_by_task.delete(task)
      task.terminate
    end
    self
  end
  alias terminate kill
  alias exit kill

  def wakeup
    Kernel.raise ThreadError, "killed thread" if __por_done?
    self
  end
  alias run wakeup

  def raise(*)
    Kernel.raise NotImplementedError, "Thread#raise is not supported on PicoRuby (a Task cannot have an exception injected)"
  end

  def [](key); @locals[key.to_sym]; end
  def []=(key, value); @locals[key.to_sym] = value; end
  def key?(key); @locals.key?(key.to_sym); end
  def keys; @locals.keys; end
  def fetch(key, *default, &block); @locals.fetch(key.to_sym, *default, &block); end

  def thread_variable_get(key); @vars[key.to_sym]; end
  def thread_variable_set(key, value); @vars[key.to_sym] = value; end
  def thread_variable?(key); @vars.key?(key.to_sym); end
  def thread_variables; @vars.keys; end

  attr_accessor :report_on_exception, :abort_on_exception
  attr_writer :name

  def name
    @name || (equal?(Thread.main) ? "main" : nil)
  end

  # CRuby priorities run -3..3 with higher first; Task's run 0..255 with
  # lower first around a default of 128
  def priority
    @task ? 128 - @task.priority : 0
  end

  def priority=(value)
    @task.priority = 128 - value.clamp(-127, 128) if @task
  end

  def group; nil; end
  def backtrace(*); []; end
  def backtrace_locations(*); []; end
  def native_thread_id; object_id; end

  def inspect
    s = status
    "#<Thread:0x#{object_id.to_s(16)}#{@name ? "@#{@name}" : ""} #{s || "dead"}>"
  end
  alias to_s inspect
end

Thread.__por_set_main

# A Mutex is a one-token Task::Queue: lock takes the token and unlock puts
# it back, so a contended lock waits in the scheduler instead of spinning,
# and taking the token is atomic with respect to preemption. As in CRuby the
# owner is a fiber, not a thread.
class Mutex
  def initialize
    @token = Task::Queue.new
    @token << true
    @owner = nil
    @owner_thread = nil
  end

  def lock
    me = Fiber.current
    raise ThreadError, "deadlock; recursive locking" if @owner.equal?(me)
    token = @token
    begin
      token.pop(true)
    rescue Task::Error
      # another fiber of this thread holds it, and only this thread could
      # resume that fiber
      if @owner_thread.equal?(Thread.current)
        raise ThreadError, "deadlock; lock already owned by another fiber belonging to the same thread"
      end
      begin
        token.pop
      rescue RuntimeError => e
        raise unless e.message.include?("C function boundary")
        raise ThreadError, "deadlock: cannot wait for a mutex from inside a C call (#{e.message})"
      end
    end
    @owner = me
    @owner_thread = Thread.current
    self
  end

  def try_lock
    return false if @owner
    @token.pop(true)
    @owner = Fiber.current
    @owner_thread = Thread.current
    true
  rescue Task::Error
    false
  end

  def unlock
    raise ThreadError, "Attempt to unlock a mutex which is not locked" unless @owner
    raise ThreadError, "Attempt to unlock a mutex which is locked by another thread/fiber" unless @owner.equal?(Fiber.current)
    @owner = nil
    @owner_thread = nil
    @token << true
    self
  end

  def synchronize
    lock
    begin
      yield
    ensure
      unlock
    end
  end

  def locked?
    !@owner.nil?
  end

  def owned?
    @owner.equal?(Fiber.current)
  end

  def sleep(timeout = nil)
    unlock
    begin
      timeout ? Kernel.sleep(timeout) : Kernel.sleep
    ensure
      lock
    end
  end
end

class Thread
  Mutex = ::Mutex
end

# Each waiter blocks on a Task::Queue of its own; signal pushes to the
# oldest one.
class ConditionVariable
  def initialize
    @waiters = []
  end

  def wait(mutex, timeout = nil)
    q = Task::Queue.new
    @waiters << q
    mutex.unlock
    begin
      if timeout
        q.pop(timeout_ms: (timeout * 1000).ceil)
      else
        q.pop
      end
    rescue RuntimeError => e
      raise unless e.message.include?("C function boundary")
      raise ThreadError, "deadlock: cannot wait on a condition from inside a C call (#{e.message})"
    ensure
      @waiters.delete(q)
      mutex.lock
    end
    self
  end

  def signal
    q = @waiters.shift
    q << true if q
    self
  end

  def broadcast
    while (q = @waiters.shift)
      q << true
    end
    self
  end
end

class ClosedQueueError < StopIteration; end

class Queue
  def initialize(items = nil)
    @q = Task::Queue.new
    @waiting = 0
    if items
      items = items.to_a
      i = 0
      n = items.size
      while i < n
        @q << items[i]
        i += 1
      end
    end
  end

  def push(obj)
    raise ClosedQueueError, "queue closed" if @q.closed?
    @q << obj
    self
  end
  alias << push
  alias enq push

  def pop(non_block = false, timeout: nil)
    q = @q
    if non_block
      raise ArgumentError, "can't set a timeout if non_block is enabled" if timeout
      # Task::Queue answers nil for a closed, empty queue; CRuby raises
      raise ThreadError, "queue empty" if q.empty?
      begin
        return q.pop(true)
      rescue Task::Error
        raise ThreadError, "queue empty"
      end
    end
    return nil if q.empty? && q.closed?
    @waiting += 1
    begin
      if timeout
        q.pop(timeout_ms: (timeout * 1000).ceil)
      else
        q.pop
      end
    rescue RuntimeError => e
      raise unless e.message.include?("C function boundary")
      raise ThreadError, "deadlock: cannot wait on a queue from inside a C call (#{e.message})"
    ensure
      @waiting -= 1
    end
  end
  alias shift pop
  alias deq pop

  def empty?; @q.empty?; end
  def size; @q.size; end
  alias length size
  def clear; @q.clear; self; end
  def close; @q.close; self; end
  def closed?; @q.closed?; end
  def num_waiting; @waiting; end

  def freeze
    raise TypeError, "cannot freeze #{inspect}"
  end
end

# A full SizedQueue makes push poll for room; consumers do not signal.
class SizedQueue < Queue
  attr_reader :max

  def initialize(max)
    raise ArgumentError, "queue size must be positive" unless max > 0
    super()
    @max = max
  end

  def max=(max)
    raise ArgumentError, "queue size must be positive" unless max > 0
    @max = max
  end

  def push(obj, non_block = false, timeout: nil)
    if size >= @max
      raise ThreadError, "queue full" if non_block
      deadline = timeout && Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      while size >= @max
        raise ClosedQueueError, "queue closed" if closed?
        return nil if deadline && Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.001
      end
    end
    super(obj)
  end
  alias << push
  alias enq push
end

class Thread
  Queue = ::Queue
  SizedQueue = ::SizedQueue
  ConditionVariable = ::ConditionVariable
end
