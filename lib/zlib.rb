# Zlib for PicoRuby: enough for libraries that only mention it. Shim:
# CRuby's zlib is a C extension. crc32 and adler32 are real; deflate and
# inflate raise NotImplementedError until a compressor is available.
module Zlib
  class Error < StandardError; end
  class DataError < Error; end
  class BufError < Error; end
  class StreamError < Error; end
  class GzipFile
    class Error < Zlib::Error; end
  end

  NO_COMPRESSION = 0
  BEST_SPEED = 1
  BEST_COMPRESSION = 9
  DEFAULT_COMPRESSION = -1
  MAX_WBITS = 15

  CRC_TABLE = (0..255).map do |n|
    c = n
    8.times { c = (c & 1) == 1 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
    c
  end

  def self.crc32(str = nil, crc = 0)
    return 0 if str.nil?
    c = crc ^ 0xFFFFFFFF
    bytes = str.bytes
    i = 0
    n = bytes.size
    while i < n
      c = CRC_TABLE[(c ^ bytes[i]) & 0xFF] ^ (c >> 8)
      i += 1
    end
    c ^ 0xFFFFFFFF
  end

  def self.adler32(str = nil, adler = 1)
    return 1 if str.nil?
    a = adler & 0xFFFF
    b = (adler >> 16) & 0xFFFF
    bytes = str.bytes
    i = 0
    n = bytes.size
    while i < n
      a = (a + bytes[i]) % 65521
      b = (b + a) % 65521
      i += 1
    end
    (b << 16) | a
  end

  class Deflate
    def self.deflate(_str, _level = DEFAULT_COMPRESSION)
      raise NotImplementedError, "Zlib::Deflate is not available on PicoRuby"
    end
  end

  class Inflate
    def self.inflate(_str)
      raise NotImplementedError, "Zlib::Inflate is not available on PicoRuby"
    end
  end

  def self.deflate(str, level = DEFAULT_COMPRESSION)
    Deflate.deflate(str, level)
  end

  def self.inflate(str)
    Inflate.inflate(str)
  end

  def self.gzip(_str, **_opts)
    raise NotImplementedError, "Zlib.gzip is not available on PicoRuby"
  end

  def self.gunzip(_str)
    raise NotImplementedError, "Zlib.gunzip is not available on PicoRuby"
  end
end
