# IO.write, IO.binread and IO.binwrite (and so File's): mruby-io has
# IO.read only. Action View reads templates with File.binread. Sent
# upstream (mruby/mruby, io-binread).
class IO
  unless respond_to?(:write)
    def self.write(path, string, offset = nil, mode: nil)
      mode ||= offset ? File::WRONLY | File::CREAT : "w"
      File.open(path, mode) do |f|
        f.seek(offset) if offset && offset > 0
        f.write(string.to_s)
      end
    end
  end

  unless respond_to?(:binread)
    def self.binread(path, length = nil, offset = 0)
      str = File.open(path, "rb") do |f|
        f.seek(offset) if offset > 0
        f.read(length)
      end
      str = str.b if str.respond_to?(:b)
      str
    end
  end

  unless respond_to?(:binwrite)
    def self.binwrite(path, string, offset = nil)
      write(path, string, offset, mode: offset ? File::WRONLY | File::CREAT | File::BINARY : "wb")
    end
  end
end

# File.mtime, atime and ctime: mruby-io has them on an open File only.
# Rails' FileUpdateChecker asks File.mtime. Candidate for mruby-io.
class File
  [:mtime, :atime, :ctime].each do |m|
    next if respond_to?(m) || !method_defined?(m)
    define_singleton_method(m) { |path| File.open(path) { |f| f.__send__(m) } }
  end
end

# Reads that CRuby returns as ASCII-8BIT: read(length), sysread and pread
# in any mode, and every read in binary mode. mruby-io returned UTF-8, so
# tzinfo's read(8) of a zoneinfo file could come back 7 characters long
# and the zone was dropped (rails time:zones:all). Sent as
# mruby/mruby#7783; loaded only while the build has the bug.
module PicoRubyOnRails
  module IOBinaryReads
    def read(*args)
      s = super
      s && (binmode? || (!args.empty? && !args[0].nil?)) ? s.b : s
    end

    def sysread(*args)
      s = super
      s && s.b
    end

    def pread(*args)
      s = super
      s && s.b
    end

    def gets(*args)
      s = super
      s && binmode? ? s.b : s
    end

    def readline(*args)
      s = super
      binmode? ? s.b : s
    end

    def readlines(*args)
      lines = super
      return lines unless binmode?
      i = 0
      n = lines.size
      while i < n
        lines[i] = lines[i].b
        i += 1
      end
      lines
    end

    def getc
      return super unless binmode?
      b = getbyte
      b && b.chr.b
    end
  end

  def self.__io_reads_utf8?
    r, w = IO.pipe
    w.write("é")
    w.close
    r.read(2).length != 2
  ensure
    r.close if r && !r.closed?
  end
end
IO.prepend(PicoRubyOnRails::IOBinaryReads) if PicoRubyOnRails.__io_reads_utf8?
