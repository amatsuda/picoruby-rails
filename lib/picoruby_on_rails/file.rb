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

# File#to_path, the path, as CRuby's IO#to_path: Pathname.new(file) reads
# it (Active Support's EncryptedFile does so for a Tempfile). Sent to
# mruby as mruby/mruby#7777; defined only where the build lacks it.
class File
  def to_path = path unless method_defined?(:to_path)
end
