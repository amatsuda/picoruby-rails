# rake test:picoruby, or libexec/picoruby test/picoruby/thread.rb (bundle exec ruby test/picoruby/thread.rb for CRuby).
# Threads, Mutex, ConditionVariable, Queue and Monitor, each probe printing
# a value that CRuby's must match.
require "monitor"

$results = []
def probe(name)
  v = yield
  $results << [name, true]
  puts "ok   #{name}: #{v.inspect}"
rescue Exception => e
  $results << [name, false]
  puts "FAIL #{name}: #{e.class}: #{e.message}"
  (e.backtrace || [])[0, 4].each { |l| puts "       #{l}" }
end

probe("value") { Thread.new { 1 + 1 }.value }
probe("args") { Thread.new(3, 4) { |a, b| a * b }.value }
probe("runs concurrently") do
  log = []
  t = Thread.new { log << :t1; sleep 0.02; log << :t2 }
  sleep 0.01
  log << :main
  t.join
  log
end
probe("join returns the thread") { t = Thread.new { }; t.join.equal?(t) }
probe("join with a timeout") { t = Thread.new { sleep 0.2 }; r = t.join(0.01); t.kill; r }
probe("exception re-raised on join") do
  t = Thread.new { Thread.current.report_on_exception = false; raise ArgumentError, "boom" }
  begin
    t.join
    :no
  rescue ArgumentError => e
    [e.message, t.status, t.alive?]
  end
end
probe("status") do
  t = Thread.new { sleep 0.1 }
  sleep 0.01
  s = [Thread.current.status, t.status, t.alive?]
  t.kill
  t.join
  s + [t.status, t.alive?]
end
probe("Thread.current and main") do
  inner = Thread.new { [Thread.current == Thread.main, Thread.current.class] }.value
  [Thread.current == Thread.main, inner]
end
probe("fiber-locals per thread") do
  Thread.current[:x] = :main
  inner = Thread.new { a = Thread.current[:x]; Thread.current[:x] = :inner; [a, Thread.current[:x]] }.value
  [inner, Thread.current[:x]]
end
probe("thread variables") do
  Thread.current.thread_variable_set(:v, 1)
  [Thread.new { Thread.current.thread_variable_get(:v) }.value, Thread.current.thread_variable_get(:v)]
end
probe("Fiber storage is inherited") do
  Fiber[:req] = "abc"
  r = Thread.new { a = Fiber[:req]; Fiber[:req] = "inner"; a }.value
  [r, Fiber[:req]]
end
probe("Mutex excludes") do
  m = Mutex.new
  counter = 0
  ts = (1..4).map do
    Thread.new do
      20.times do
        m.synchronize do
          v = counter
          sleep 0.0005
          counter = v + 1
        end
      end
    end
  end
  ts.each(&:join)
  counter
end
probe("Mutex state") do
  m = Mutex.new
  a = [m.locked?, m.try_lock, m.locked?, m.owned?, m.try_lock]
  other = Thread.new { [m.try_lock, m.owned?] }.value
  m.unlock
  a + other + [m.locked?]
end
probe("recursive lock raises") { m = Mutex.new; m.lock; begin; m.lock; rescue ThreadError => e; e.class; ensure; m.unlock; end }
probe("a Mutex is owned by a fiber") do
  m = Mutex.new
  m.lock
  r = Fiber.new { [m.owned?, (begin; m.lock; rescue ThreadError => e; e.message; end)] }.resume
  m.unlock
  r
end
probe("unlock by another thread raises") do
  m = Mutex.new
  m.lock
  r = Thread.new { begin; m.unlock; :no; rescue ThreadError; :raised; end }.value
  m.unlock
  r
end
probe("ConditionVariable") do
  m = Mutex.new
  cv = ConditionVariable.new
  ready = false
  log = []
  t = Thread.new { m.synchronize { cv.wait(m) until ready; log << :woken } }
  sleep 0.01
  m.synchronize { ready = true; log << :signal; cv.signal }
  t.join
  log
end
probe("ConditionVariable timeout") { m = Mutex.new; cv = ConditionVariable.new; m.synchronize { cv.wait(m, 0.01) }; m.owned? }
probe("Queue") do
  q = Queue.new
  consumer = Thread.new { out = []; while (v = q.pop); out << v; end; out }
  3.times { |i| q << i; sleep 0.001 }
  q.close
  consumer.value
end
probe("Queue non_block and timeout") do
  q = Queue.new
  a = begin; q.pop(true); rescue ThreadError => e; e.message; end
  b = q.pop(timeout: 0.01)
  q.close
  c = begin; q.pop(true); rescue ThreadError => e; e.message; end
  d = begin; q << 1; rescue ClosedQueueError => e; e.class; end
  [a, b, c, d, q.pop]
end
probe("Queue num_waiting") do
  q = Thread::Queue.new
  t = Thread.new { q.pop }
  sleep 0.01
  n = q.num_waiting
  q << :x
  [n, t.value, q.num_waiting]
end
probe("SizedQueue") do
  q = SizedQueue.new(1)
  q << 1
  full = begin; q.push(2, true); rescue ThreadError => e; e.message; end
  t = Thread.new { q << 2; :pushed }
  sleep 0.01
  first = q.pop
  [full, first, t.value, q.pop]
end
probe("Monitor is reentrant") { mon = Monitor.new; mon.synchronize { mon.synchronize { mon.mon_owned? } } }
probe("Monitor excludes") do
  mon = Monitor.new
  log = []
  t = Thread.new { mon.synchronize { log << :t_in; sleep 0.02; log << :t_out } }
  sleep 0.005
  mon.synchronize { log << :main }
  t.join
  log
end
probe("MonitorMixin condition") do
  buf = []
  buf.extend(MonitorMixin)
  cond = buf.new_cond
  consumer = Thread.new { buf.synchronize { cond.wait_while { buf.empty? }; buf.shift } }
  sleep 0.01
  buf.synchronize { buf << :item; cond.signal }
  consumer.value
end
probe("MonitorMixin in a class") do
  c = Class.new { include MonitorMixin; def initialize; super; @n = 0; end; def bump; synchronize { synchronize { @n += 1 } }; end }
  o = c.new
  ts = (1..3).map { Thread.new { 5.times { o.bump } } }
  ts.each(&:join)
  o.bump
end
probe("kill") do
  log = []
  t = Thread.new { loop { log << :tick; sleep 0.005 } }
  sleep 0.02
  t.kill
  n = log.size
  sleep 0.02
  [n == log.size, t.alive?, t.status]
end
probe("Thread.list") { t = Thread.new { sleep 0.05 }; sleep 0.001; r = [Thread.list.include?(Thread.main), Thread.list.include?(t)]; t.kill; r }
probe("a sleeping thread does not keep the process alive") { Thread.new { loop { sleep 0.01 } }; :started }

failed = $results.count { |_, ok| !ok }
puts "#{$results.size - failed}/#{$results.size} passed"
