# Thread for a build without mruby-task (see thread.rb): a new thread runs its
# block at once. Libraries still touch Thread.current and build Mutexes.
class ThreadError < StandardError; end

class Thread
  def self.current
    @current ||= new
  end

  def self.main
    current
  end

  def self.pass; end

  def initialize(*)
    @locals = {}
  end

  def [](key); @locals[key]; end
  def []=(key, value); @locals[key] = value; end
  def key?(key); @locals.key?(key); end
  def thread_variable_get(key); @locals[key]; end
  def thread_variable_set(key, value); @locals[key] = value; end
  def alive?; true; end
  def name; nil; end
end

class Mutex
  def synchronize; yield; end
  def lock; self; end
  def unlock; self; end
  def try_lock; true; end
  def locked?; false; end
  def owned?; false; end
end

class Thread
  Mutex = ::Mutex
end

# Thread::Queue and friends. Single-threaded: pop on an empty queue raises
# instead of blocking, since nothing could ever push.
class ClosedQueueError < StopIteration; end

class Queue
  def initialize(items = nil)
    @items = items ? items.to_a.dup : []
    @closed = false
  end

  def push(obj)
    raise ClosedQueueError, "queue closed" if @closed
    @items.push(obj)
    self
  end
  alias << push
  alias enq push

  def pop(non_block = false, timeout: nil)
    if @items.empty?
      return nil if @closed || timeout
      raise ThreadError, "queue empty" if non_block
      raise ThreadError, "No live threads left. Deadlock?"
    end
    @items.shift
  end
  alias shift pop
  alias deq pop

  def empty?; @items.empty?; end
  def size; @items.size; end
  alias length size
  def clear; @items.clear; self; end
  def close; @closed = true; self; end
  def closed?; @closed; end
  def num_waiting; 0; end
end

class SizedQueue < Queue
  attr_accessor :max

  def initialize(max)
    super()
    @max = max
  end

  def push(obj, non_block = false, timeout: nil)
    raise ThreadError, "queue full" if @items.size >= @max
    super(obj)
  end
  alias << push
  alias enq push
end

class ConditionVariable
  def wait(mutex, timeout = nil); self; end
  def signal; self; end
  def broadcast; self; end
end

class Thread
  Queue = ::Queue
  SizedQueue = ::SizedQueue
  ConditionVariable = ::ConditionVariable

  def self.handle_interrupt(*); yield; end
  def self.list; [current]; end
  def self.abort_on_exception=(v); v; end
  def self.report_on_exception=(v); v; end
  def self.new(*args, &block)
    # No threads: run the block now and hand back a finished pseudo thread.
    t = allocate
    t.__send__(:initialize)
    t.instance_variable_set(:@value, block ? block.call(*args) : nil)
    t
  end
  def join(*); self; end
  def value; @value; end
  def status; false; end
  def kill; self; end
  def wakeup; self; end
  def abort_on_exception=(v); v; end
  def report_on_exception=(v); v; end
  def name=(v); v; end
  def group; nil; end
end
