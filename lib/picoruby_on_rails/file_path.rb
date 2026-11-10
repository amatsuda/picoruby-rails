# mruby-io takes a Pathname (anything with to_path) as a path since
# mruby/mruby#7787, but Dir.glob still wants its patterns as Strings, and
# the File readers and writers take no encoding options.
module PicoRubyOnRails
  module ToPathArgs
    def self.convert(args)
      i = 0
      n = args.size
      while i < n
        a = args[i]
        if Array === a
          args[i] = convert(a.dup)
        elsif !(String === a) && a.respond_to?(:to_path)
          args[i] = a.to_path
        end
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

PicoRubyOnRails::ToPathArgs.wrap(File, %i[read write binread binwrite open new foreach readlines])
PicoRubyOnRails::ToPathArgs.wrap(Dir, %i[glob []])
