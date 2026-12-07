# The parts of CRuby's openssl that Rails and Rack use, over
# picoruby-mbedtls and picoruby-digest. Candidate for PicoRuby: an
# OpenSSL-compatible layer in picoruby-mbedtls.
#
# - Digest: SHA256, SHA1 and MD5, over the Digest classes of picoruby-digest
# - HMAC: in Ruby over Digest, so every digest above works
# - Cipher: the AES-CBC and AES-GCM ciphers MbedTLS::Cipher has. The input
#   is collected and enciphered by final, since mbedtls wants the key, the
#   IV and the additional data before any input, and OpenSSL callers set the
#   tag and the additional data in either order.
# - PKCS5.pbkdf2_hmac, fixed_length_secure_compare, Random.random_bytes
require "digest"

module OpenSSL
  class OpenSSLError < StandardError; end

  def self.__xor(a, b)
    x = a.unpack("C*")
    y = b.unpack("C*")
    i = 0
    n = x.size
    while i < n
      x[i] ^= y[i]
      i += 1
    end
    x.pack("C*")
  end

  def self.fixed_length_secure_compare(a, b)
    raise ArgumentError, "inputs must be of equal length" unless a.bytesize == b.bytesize
    r = 0
    i = 0
    n = a.bytesize
    while i < n
      r |= a.getbyte(i) ^ b.getbyte(i)
      i += 1
    end
    r == 0
  end

  module Random
    def self.random_bytes(n)
      ::Random.urandom(n)
    end
  end

  class Digest < ::Digest::Class
    IMPLEMENTATIONS = {
      "SHA256" => ::Digest::SHA256,
      "SHA1" => ::Digest::SHA1,
      "MD5" => ::Digest::MD5,
    }

    # OpenSSL::Digest.digest("SHA256", data), but SHA256.digest(data)
    def self.digest(*args)
      __new_for(args).update(args.last).digest
    end

    def self.hexdigest(*args)
      __new_for(args).update(args.last).hexdigest
    end

    def self.base64digest(*args)
      __new_for(args).update(args.last).base64digest
    end

    def self.__new_for(args)
      equal?(OpenSSL::Digest) ? new(args[0]) : new
    end

    attr_reader :name

    def initialize(name = nil, data = nil)
      name = name.name if name.is_a?(OpenSSL::Digest)
      @name = name.to_s.upcase.delete("-")
      impl = IMPLEMENTATIONS[@name]
      raise RuntimeError, "Unsupported digest algorithm (#{name})." unless impl
      @md = impl.new
      update(data) if data
    end

    # a copy goes on from where this one is, apart from it
    def initialize_copy(other)
      super
      @md = @md.dup
    end

    def update(str)
      @md.update(str)
      self
    end

    def reset
      @md.reset
      self
    end

    def digest_length
      @md.digest_length
    end

    def block_length
      @md.block_length
    end

    private def finish
      @md.__send__(:finish)
    end

    class SHA256 < Digest
      def initialize(data = nil); super("SHA256", data); end
    end

    class SHA1 < Digest
      def initialize(data = nil); super("SHA1", data); end
    end

    class MD5 < Digest
      def initialize(data = nil); super("MD5", data); end
    end
  end

  class HMAC
    def self.digest(digest, key, data)
      new(key, digest).update(data).digest
    end

    def self.hexdigest(digest, key, data)
      new(key, digest).update(data).hexdigest
    end

    def self.base64digest(digest, key, data)
      new(key, digest).update(data).base64digest
    end

    def initialize(key, digest)
      @digest_name = digest.is_a?(OpenSSL::Digest) ? digest.name : OpenSSL::Digest.new(digest).name
      block = 64
      key = key.to_s
      key = OpenSSL::Digest.new(@digest_name).digest(key) if key.bytesize > block
      key += "\0" * (block - key.bytesize)
      @ipad = OpenSSL.__xor(key, "\x36" * block)
      @opad = OpenSSL.__xor(key, "\x5c" * block)
      reset
    end

    # a copy goes on from where this one is, apart from it
    def initialize_copy(other)
      @inner = other.instance_variable_get(:@inner).dup
    end

    def reset
      @inner = OpenSSL::Digest.new(@digest_name)
      @inner.update(@ipad)
      self
    end

    def update(data)
      @inner.update(data)
      self
    end
    alias << update

    def digest
      outer = OpenSSL::Digest.new(@digest_name)
      outer.update(@opad)
      outer.update(@inner.digest)
      outer.digest
    end

    def hexdigest
      digest.unpack1("H*")
    end
    alias to_s hexdigest

    def base64digest
      [digest].pack("m0")
    end

    def ==(other)
      other.is_a?(HMAC) && OpenSSL.fixed_length_secure_compare(digest, other.digest)
    end
  end

  module PKCS5
    def self.pbkdf2_hmac(pass, salt, iter, keylen, digest)
      h = HMAC.new(pass, digest)
      out = ""
      block = 1
      while out.bytesize < keylen
        h.reset
        h.update(salt)
        h.update([block].pack("N"))
        u = h.digest
        t = u
        j = 1
        while j < iter
          h.reset
          h.update(u)
          u = h.digest
          t = OpenSSL.__xor(t, u)
          j += 1
        end
        out << t
        block += 1
      end
      out.byteslice(0, keylen)
    end

    def self.pbkdf2_hmac_sha1(pass, salt, iter, keylen)
      pbkdf2_hmac(pass, salt, iter, keylen, "SHA1")
    end
  end

  class Cipher
    class CipherError < OpenSSLError; end

    def self.ciphers
      MbedTLS::Cipher.ciphers.map(&:downcase)
    end

    attr_reader :key_len, :iv_len

    def initialize(name)
      @name = name.to_s.upcase
      unless MbedTLS::Cipher.ciphers.include?(@name)
        raise RuntimeError, "unsupported cipher algorithm (#{name})"
      end
      @gcm = @name.end_with?("-GCM")
      @key_len = @name.split("-")[1].to_i / 8
      @iv_len = @gcm ? 12 : 16
      @mode = :encrypt
      @data = ""
      @auth_data = ""
      @auth_tag = nil
    end

    def name
      @name.downcase
    end

    def authenticated?
      @gcm
    end

    def encrypt
      @mode = :encrypt
      self
    end

    def decrypt
      @mode = :decrypt
      self
    end

    def key=(key)
      raise ArgumentError, "key must be #{@key_len} bytes" unless key.bytesize == @key_len
      @key = key
    end

    def iv=(iv)
      raise ArgumentError, "iv must be #{@iv_len} bytes" unless iv.bytesize == @iv_len
      @iv = iv
    end

    def iv_len=(n)
      @iv_len = n
    end

    def random_iv
      self.iv = ::Random.urandom(@iv_len)
    end

    def random_key
      self.key = ::Random.urandom(@key_len)
    end

    def auth_data=(data)
      @auth_data = data
    end

    def auth_tag=(tag)
      @auth_tag = tag
    end

    def auth_tag(len = 16)
      raise CipherError, "retrieving the authentication tag failed" unless @tag
      @tag.byteslice(0, len)
    end

    def padding=(n)
      n
    end

    def reset
      @data = ""
      self
    end

    def update(data)
      @data << data
      ""
    end
    alias << update

    def final
      c = MbedTLS::Cipher.new(@name)
      @mode == :encrypt ? c.encrypt : c.decrypt
      c.key = @key
      c.iv = @iv
      c.update_ad(@auth_data) if @gcm
      out = @data.empty? ? "" : c.update(@data)
      out += c.finish
      if @gcm
        if @mode == :encrypt
          @tag = c.write_tag
        else
          raise CipherError, "" unless @auth_tag && c.check_tag(@auth_tag)
        end
      end
      @data = ""
      out
    rescue RuntimeError => e
      raise CipherError, e.message
    end
  end
end
