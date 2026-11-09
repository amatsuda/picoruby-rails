# Kernel#caller_locations and Thread::Backtrace::Location over Kernel#caller.
# PicoRuby's caller gives "path:line:in meth" / "path:line" strings.
# Candidate for PicoRuby.
class Thread
  module Backtrace
    class Location
      attr_reader :path, :lineno, :label

      def initialize(str)
        @str = str
        parts = str.split(":")
        # a path may itself contain ":" only on Windows; not handled
        @path = parts[0]
        @lineno = parts[1].to_i
        rest = parts[2]
        @label = rest ? rest.sub(/\Ain /, "") : nil
      end

      def absolute_path; @path; end
      def base_label; @label; end
      def to_s; @str; end
      def inspect; @str.inspect; end
    end
  end
end

module Kernel
  unless method_defined?(:caller_locations)
    def caller_locations(start = 1, length = nil)
      frames = caller(start + 1)
      return nil if frames.nil?
      frames = frames[0, length] if length
      out = []
      i = 0
      while i < frames.size
        out << Thread::Backtrace::Location.new(frames[i])
        i += 1
      end
      out
    end
  end
end

class Thread
  # Ruby 3.2's Thread.each_caller_location, with the start and length Ruby
  # 3.4 added; a Location per frame above the caller, nearest first.
  def self.each_caller_location(start = 1, length = nil)
    locs = Kernel.instance_method(:caller_locations).bind(self).call(start + 1, length)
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

# Exception#backtrace_locations: the backtrace as Locations, nil before the
# exception is raised, as in CRuby. Rails' exception pages read it.
class Exception
  unless method_defined?(:backtrace_locations)
    def backtrace_locations
      bt = backtrace
      return nil unless bt
      out = []
      i = 0
      n = bt.size
      while i < n
        out << Thread::Backtrace::Location.new(bt[i])
        i += 1
      end
      out
    end
  end
end
