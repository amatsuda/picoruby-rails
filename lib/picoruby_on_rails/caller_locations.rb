# Thread.each_caller_location over mruby's Kernel#caller_locations
# (mruby-kernel-ext, which also gives Exception#backtrace_locations).
class Thread
  # Ruby 3.2's Thread.each_caller_location, with the start and length Ruby
  # 3.4 added; a Location per frame above the caller, nearest first.
  def self.each_caller_location(start = 1, length = nil)
    locs = caller_locations(start + 1, length)
    return nil if locs.nil?
    i = 0
    n = locs.size
    while i < n
      yield locs[i]
      i += 1
    end
    nil
  end
end
