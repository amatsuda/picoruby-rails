# File.readable?, File.executable?, File.mtime, File.ftype and the rest of
# CRuby's FileTest that mruby-io leaves out, over File::Stat from
# mruby-file-stat (build_config.rb builds it in). Rails' app generator
# asks File.executable? of the binstubs it writes. A predicate is false
# for a path that is not there, as in CRuby; a reader raises.
module PicoRubyOnRails
  module FileTest
    PREDICATES = %i[
      readable? readable_real? writable? writable_real? executable? executable_real?
      owned? grpowned? setuid? setgid? sticky? chardev? blockdev?
    ]
    # these answer an Integer or nil instead of true or false
    NIL_OR_VALUE = %i[world_readable? world_writable?]
    READERS = %i[mtime atime ctime birthtime]

    def self.define(names, missing)
      sc = ::File.singleton_class
      i = 0
      n = names.size
      while i < n
        name = names[i]
        unless ::File.respond_to?(name)
          define_one(sc, name, missing)
        end
        i += 1
      end
    end

    # its own method, so that each block closes over its own name
    def self.define_one(sc, name, missing)
      if missing == :raise
        sc.__send__(:define_method, name) { |path| ::File.stat(path).__send__(name) }
      else
        sc.__send__(:define_method, name) do |path|
          begin
            ::File.stat(path).__send__(name)
          rescue SystemCallError
            missing
          end
        end
      end
    end
  end
end

PicoRubyOnRails::FileTest.define(PicoRubyOnRails::FileTest::PREDICATES, false)
PicoRubyOnRails::FileTest.define(PicoRubyOnRails::FileTest::NIL_OR_VALUE, nil)
PicoRubyOnRails::FileTest.define(PicoRubyOnRails::FileTest::READERS, :raise)

# ftype names a link a link, so it reads the link itself
unless File.respond_to?(:ftype)
  def File.ftype(path)
    File.lstat(path).ftype
  end
end

# the same file: one device and inode, after links; false when either is
# not there. Either may be an open IO, as when Tempfile asks it of its
# file and that file's path.
unless File.respond_to?(:identical?)
  def File.identical?(a, b)
    sa = IO === a ? a.stat : File.stat(a)
    sb = IO === b ? b.stat : File.stat(b)
    sa.dev == sb.dev && sa.ino == sb.ino
  rescue SystemCallError
    false
  end
end
