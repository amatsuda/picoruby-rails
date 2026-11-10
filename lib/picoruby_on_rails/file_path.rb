# The File readers and writers take no encoding options in mruby-io.
# (Pathname arguments need nothing here since mruby/mruby#7787 and #7789.)
module PicoRubyOnRails
  module EncodingArgs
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
          kw = EncodingArgs.strip_encoding(args, kw)
          kw.empty? ? super(*args, &blk) : super(*args, **kw, &blk)
        end
      end
      klass.singleton_class.prepend(mod)
    end
  end
end

PicoRubyOnRails::EncodingArgs.wrap(File, %i[read write binread binwrite open new foreach readlines])
