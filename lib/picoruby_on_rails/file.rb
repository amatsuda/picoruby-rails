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
# Rails' `notes` reads each source file with it. Defined only where the
# build lacks it.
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
