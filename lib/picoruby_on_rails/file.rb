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
# passes keywords on to new" (mruby/mruby#7775); loaded only while the build has the bug.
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

# File.new with perm:, in place of the positional permission, as in
# CRuby; mruby-io ignored it. Sent to mruby as "mruby-io: File.new takes
# perm:" (mruby/mruby#7776); loaded only while the build ignores it.
class File
  needs_patch = begin
    File.new("/dev/null", "r", 0644, perm: 0600).close
    true
  rescue ArgumentError
    false
  end

  if needs_patch
    alias __por_initialize_without_perm initialize

    def initialize(fd_or_path, mode = "r", perm = nil, **opts)
      # a nil perm: stands for no keyword, as a nil positional one does
      kw_perm = opts.delete(:perm)
      unless kw_perm.nil?
        raise ArgumentError, "perm specified twice" unless perm.nil?
        perm = kw_perm
      end
      perm ||= 0666
      if opts.empty?
        __por_initialize_without_perm(fd_or_path, mode, perm)
      else
        __por_initialize_without_perm(fd_or_path, mode, perm, **opts)
      end
    end
  end
end

# File#to_path, the path, as CRuby's IO#to_path: Pathname.new(file) reads
# it (Active Support's EncryptedFile does so for a Tempfile). Candidate
# for mruby-io.
class File
  def to_path = path unless method_defined?(:to_path)
end
