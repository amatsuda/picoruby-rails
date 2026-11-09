# Digest for PicoRuby. CRuby's digest is a C extension; this one computes
# SHA256 and SHA1 with picoruby-mbedtls (MbedTLS::Digest) and MD5 in Ruby,
# since the mbedtls configuration leaves MD5 out. Candidate for PicoRuby:
# a digest gem over picoruby-mbedtls.
#
# The data is kept until it is digested, so digest can be asked for any
# number of times while more is appended, as with CRuby's.
module Digest
  class Class
    def self.digest(str, *args)
      new(*args).update(str).digest
    end

    def self.hexdigest(str, *args)
      new(*args).update(str).hexdigest
    end

    def self.base64digest(str, *args)
      new(*args).update(str).base64digest
    end

    def self.file(path, *args)
      new(*args).update(File.read(path))
    end

    def initialize
      @data = ""
    end

    def initialize_copy(other)
      @data = other.instance_variable_get(:@data).dup
    end

    def update(str)
      @data << str.to_s
      self
    end
    alias << update

    def reset
      @data = ""
      self
    end

    # With a String, the digest of that alone, and the object is reset.
    def digest(str = nil)
      if str
        reset
        update(str)
        d = finish_digest(@data)
        reset
        return d
      end
      finish_digest(@data)
    end

    def digest!
      d = finish_digest(@data)
      reset
      d
    end

    def hexdigest(str = nil)
      digest(str).unpack1("H*")
    end

    def hexdigest!
      digest!.unpack1("H*")
    end

    def base64digest(str = nil)
      [digest(str)].pack("m0")
    end

    def to_s
      hexdigest
    end

    def inspect
      "#<#{self.class.name}: #{hexdigest}>"
    end

    def ==(other)
      if other.is_a?(Digest::Class)
        digest == other.digest
      else
        s = other.to_s
        s == hexdigest || s == digest
      end
    end

    def digest_length
      digest.bytesize
    end
    alias length digest_length
    alias size digest_length
  end

  Instance = Class
  Base = Class

  class SHA256 < Base
    def block_length; 64; end

    private def finish_digest(data)
      d = MbedTLS::Digest.new(:sha256)
      d.update(data)
      d.finish
    end
  end

  class SHA1 < Base
    def block_length; 64; end

    private def finish_digest(data)
      d = MbedTLS::Digest.new(:sha1)
      d.update(data)
      d.finish
    end
  end

  # SHA2.new(256) only: mbedtls here has no SHA-384 or SHA-512.
  class SHA2 < SHA256
    def initialize(bitlen = 256)
      raise ArgumentError, "unsupported bit length: #{bitlen}" unless bitlen == 256
      super()
    end
  end

  class MD5 < Base
    def block_length; 64; end

    S = [7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
         5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
         4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
         6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21]
    K = [
      0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
      0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
      0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
      0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
      0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
      0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
      0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
      0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
    ]
    MASK = 0xffffffff

    private def finish_digest(data)
      msg = data.dup
      bitlen = msg.bytesize * 8
      msg << "\x80"
      msg << "\0" while msg.bytesize % 64 != 56
      msg << [bitlen & MASK, (bitlen >> 32) & MASK].pack("VV")
      a0 = 0x67452301
      b0 = 0xefcdab89
      c0 = 0x98badcfe
      d0 = 0x10325476
      s = S
      k = K
      off = 0
      n = msg.bytesize
      while off < n
        m = msg.byteslice(off, 64).unpack("V16")
        a = a0
        b = b0
        c = c0
        d = d0
        i = 0
        while i < 64
          if i < 16
            f = (b & c) | (~b & d)
            g = i
          elsif i < 32
            f = (d & b) | (~d & c)
            g = (5 * i + 1) % 16
          elsif i < 48
            f = b ^ c ^ d
            g = (3 * i + 5) % 16
          else
            f = c ^ (b | (~d & MASK))
            g = (7 * i) % 16
          end
          f = (f + a + k[i] + m[g]) & MASK
          a = d
          d = c
          c = b
          r = s[i]
          b = (b + (((f << r) | (f >> (32 - r))) & MASK)) & MASK
          i += 1
        end
        a0 = (a0 + a) & MASK
        b0 = (b0 + b) & MASK
        c0 = (c0 + c) & MASK
        d0 = (d0 + d) & MASK
        off += 64
      end
      [a0, b0, c0, d0].pack("V4")
    end
  end
end
