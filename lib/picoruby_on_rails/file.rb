# File.new with keyword options (mode:, autoclose:, path:), as CRuby takes
# them. mruby-io's File#initialize passed the keywords on as the mode and
# raised TypeError; the logger gem opens a File that way at load time.
# Stands in for mruby/mruby#7740 (notes/patches/0003); drops out by itself
# once the fix is in the build.
class File
  needs_patch = begin
    File.new(1, autoclose: false, path: "").path == ""
    false
  rescue TypeError
    true
  end

  if needs_patch
    def initialize(fd_or_path, mode = "r", perm = 0666, **opts)
      mode = opts[:mode] if opts[:mode]
      if Integer === fd_or_path
        @path = opts[:path]
        super(fd_or_path, mode)
        self.autoclose = false if opts[:autoclose] == false
      else
        @path = fd_or_path
        fd = IO.sysopen(@path, mode, perm)
        super(fd, mode)
      end
    end
  end
end

# IO.open and File.open pass keywords on to new: mruby-io handed new the
# arguments alone, so File.open(path, mode, perm: 0600), as Tempfile does
# it, took the Hash for the permission. Sent to mruby as "mruby-io: IO.open
# passes keywords on to new"; loaded only while the build has the bug.
class IO
  needs_patch = begin
    File.open("/dev/null", "r", binmode: true) {}
    false
  rescue TypeError
    true
  end

  if needs_patch
    def self.open(*args, **opts, &block)
      io = opts.empty? ? new(*args) : new(*args, **opts)
      return io unless block
      begin
        yield io
      ensure
        begin
          io.close unless io.closed?
        rescue StandardError
        end
      end
    end
  end
end
