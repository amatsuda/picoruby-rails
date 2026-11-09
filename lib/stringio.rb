# StringIO. Shim: CRuby's stringio is a C extension.
class StringIO
  attr_accessor :string, :pos, :lineno

  def initialize(string = +"", mode = nil)
    @string = string
    @pos = 0
    @lineno = 0
    @closed = false
  end

  def self.open(string = +"", mode = nil)
    io = new(string, mode)
    return io unless block_given?
    yield io
  end

  def write(*objs)
    n = 0
    i = 0
    while i < objs.size
      s = objs[i].to_s
      if @pos == @string.bytesize
        @string << s
      else
        head = @string.byteslice(0, @pos)
        tail = @string.byteslice(@pos + s.bytesize, @string.bytesize) || ""
        @string.replace(head + s + tail)
      end
      @pos += s.bytesize
      n += s.bytesize
      i += 1
    end
    n
  end

  def <<(obj)
    write(obj)
    self
  end

  def print(*objs)
    write(*objs)
    nil
  end

  def puts(*objs)
    if objs.empty?
      write("\n")
      return nil
    end
    i = 0
    while i < objs.size
      o = objs[i]
      if o.is_a?(Array)
        puts(*o)
      else
        s = o.to_s
        write(s)
        write("\n") unless s.end_with?("\n")
      end
      i += 1
    end
    nil
  end

  def printf(fmt, *args)
    write(format(fmt, *args))
    nil
  end

  def putc(c)
    write(c.is_a?(Integer) ? c.chr : c.to_s[0])
    c
  end

  def read(length = nil, outbuf = nil)
    avail = @string.bytesize - @pos
    if length.nil?
      s = @string.byteslice(@pos, avail) || ""
      @pos = @string.bytesize
    else
      return (length == 0 ? "" : nil) if avail <= 0
      s = @string.byteslice(@pos, length) || ""
      @pos += s.bytesize
    end
    outbuf ? outbuf.replace(s) : s
  end

  def gets(sep = "\n", limit = nil)
    return nil if eof?
    r = @string.byteslice(@pos, @string.bytesize - @pos)
    idx = sep ? r.index(sep) : nil
    line = idx ? r[0, idx + sep.size] : r
    @pos += line.bytesize
    @lineno += 1
    line
  end

  def each_line(sep = "\n")
    while (line = gets(sep))
      yield line
    end
    self
  end
  alias each each_line

  def readlines(sep = "\n")
    lines = []
    while (line = gets(sep))
      lines << line
    end
    lines
  end

  def getc
    return nil if eof?
    c = @string.byteslice(@pos, @string.bytesize - @pos)[0]
    @pos += c.bytesize
    c
  end

  def ungetc(c)
    s = c.is_a?(Integer) ? c.chr : c
    @pos -= s.bytesize
    @pos = 0 if @pos < 0
    nil
  end

  def eof?
    @pos >= @string.bytesize
  end
  alias eof eof?

  def rewind
    @pos = 0
    @lineno = 0
    0
  end

  def seek(offset, whence = 0)
    @pos = case whence
           when 0 then offset
           when 1 then @pos + offset
           else @string.bytesize + offset
           end
    0
  end

  def tell; @pos; end
  def size; @string.bytesize; end
  alias length size
  def truncate(len); @string.replace(@string.byteslice(0, len)); 0; end
  def flush; self; end
  def sync; true; end
  def sync=(v); v; end
  def fsync; 0; end
  def close; @closed = true; nil; end
  def closed?; @closed; end
  def close_read; nil; end
  def close_write; nil; end
  def tty?; false; end
  alias isatty tty?
  def binmode; self; end
  def set_encoding(*); self; end
  def external_encoding; nil; end
  def fileno; nil; end
  def read_nonblock(len, buf = nil, exception: true); read(len, buf); end
  def write_nonblock(s, exception: true); write(s); end
  def readpartial(len, buf = nil); read(len, buf); end
end
