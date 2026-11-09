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
