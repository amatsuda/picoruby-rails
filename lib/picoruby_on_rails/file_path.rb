# File and Dir class methods with a path that is a Pathname (or anything
# with to_path), as CRuby takes them; mruby-io wants a String. Rails passes
# Pathnames to File.join, File.exist?, Dir.glob and the rest everywhere.
# The to_path part is sent as mruby/mruby#7787.
module PicoRubyOnRails
  module ToPathArgs
    def self.convert(args)
      i = 0
      n = args.size
      while i < n
        a = args[i]
        args[i] = a.to_path if !(String === a) && a.respond_to?(:to_path)
        i += 1
      end
      args
    end

    # mruby has UTF-8 and binary only: the encoding options go, and so
    # does the :enc part of a mode such as "r:UTF-8" or "rb:BOM|UTF-8"
    ENCODING_KEYS = [:external_encoding, :internal_encoding, :encoding]

    def self.strip_encoding(args, kw)
      kw = kw.reject { |k, _| ENCODING_KEYS.include?(k) } unless kw.empty?
      if (m = kw[:mode]).is_a?(String) && m.include?(":")
        kw = kw.merge(mode: m.split(":").first)
      end
      i = 1
      while i < args.size && i < 3
        a = args[i]
        args[i] = a.split(":").first if a.is_a?(String) && a.include?(":") && a =~ /\A[rwa]\+?[bt]?:/
        i += 1
      end
      kw
    end

    def self.wrap(klass, names)
      mod = Module.new
      names.each do |m|
        next unless klass.respond_to?(m)
        mod.__send__(:define_method, m) do |*args, **kw, &blk|
          ToPathArgs.convert(args)
          kw = ToPathArgs.strip_encoding(args, kw)
          kw.empty? ? super(*args, &blk) : super(*args, **kw, &blk)
        end
      end
      klass.singleton_class.prepend(mod)
    end
  end
end

PicoRubyOnRails::ToPathArgs.wrap(File, %i[
  join exist? file? directory? readable? writable? executable? size size? zero? empty?
  read write binread binwrite open new foreach readlines expand_path absolute_path realpath
  dirname basename extname split mtime atime ctime stat lstat symlink? delete unlink rename
  chmod utime ftype fnmatch fnmatch? path
])
PicoRubyOnRails::ToPathArgs.wrap(Dir, %i[
  glob [] exist? entries children each_child foreach mkdir rmdir delete unlink chdir empty? open new
])
