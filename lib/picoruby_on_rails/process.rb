# Process. Shim: no mruby-process in this build (it needs mruby-signal).
module Process
  CLOCK_REALTIME = 0
  CLOCK_MONOTONIC = 1
  CLOCK_PROCESS_CPUTIME_ID = 2

  def self.pid
    0
  end

  def self.clock_gettime(clock_id = CLOCK_REALTIME, unit = :float_second)
    t = Time.now
    case unit
    when :float_second then t.to_f
    when :float_millisecond then t.to_f * 1000.0
    when :float_microsecond then t.to_f * 1_000_000.0
    when :second then t.to_i
    when :millisecond then (t.to_f * 1000).to_i
    when :microsecond then (t.to_f * 1_000_000).to_i
    when :nanosecond then (t.to_f * 1_000_000_000).to_i
    else t.to_f
    end
  end

  def self.respond_to_fork?
    false
  end

  class Status
    def success?; true; end
    def exitstatus; 0; end
  end
end
