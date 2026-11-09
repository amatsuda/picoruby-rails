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

# IO.readlines (and so File.readlines): mruby-io had IO#readlines only.
# Rails' `notes` reads each source file with it. Sent as
# mruby/mruby#7779; defined only where the build lacks it.
unless IO.respond_to?(:readlines)
  class IO
    def self.readlines(path, *args, chomp: false, mode: "r")
      lines = File.open(path, mode) { |f| f.readlines(*args) }
      return lines unless chomp
      sep = args[0]
      i = 0
      n = lines.size
      while i < n
        lines[i] = sep.is_a?(String) ? lines[i].chomp(sep) : lines[i].chomp
        i += 1
      end
      lines
    end
  end
end

# File.utime: not in mruby-io, and not writable in Ruby, so this runs
# touch(1) on each file, -a and -m apart, nil being now. FileUtils.touch
# sets the times with it (rails dev:cache, rails restart). Sent as
# mruby/mruby#7781; defined only where the build lacks it.
unless File.respond_to?(:utime)
  class File
    def self.utime(atime, mtime, *paths)
      i = 0
      n = paths.size
      while i < n
        path = paths[i]
        path = path.to_path if !(String === path) && path.respond_to?(:to_path)
        raise Errno::ENOENT, path unless File.exist?(path)
        __por_touch("-a", atime, path)
        __por_touch("-m", mtime, path)
        i += 1
      end
      n
    end

    def self.__por_touch(which, time, path)
      args = ["touch", "-c", which]
      if time
        time = Time.at(time) unless Time === time
        args << "-t" << time.strftime("%Y%m%d%H%M.%S")
      end
      args << path
      system(*args) or raise SystemCallError, "touch #{path}"
    end
  end
end
