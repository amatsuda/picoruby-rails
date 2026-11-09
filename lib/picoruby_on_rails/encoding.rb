# Encoding constants beyond mruby-encoding's UTF_8 and ASCII_8BIT.
#
# mruby-encoding represents an encoding as its name String (Encoding::UTF_8
# is "UTF-8"), and defines only the two it supports. Code that merely names
# other encodings (Active Support's transliterate lists US_ASCII and GB18030)
# gets the name String here. Candidate for mruby-encoding: Encoding::US_ASCII
# at least, as every String of ASCII bytes is also US-ASCII.
unless Encoding.const_defined?(:US_ASCII)
  Encoding.const_set(:US_ASCII, "US-ASCII".freeze)
  Encoding.const_set(:ASCII, Encoding::US_ASCII)
end
# the version of CRuby's unicode_normalize tables on the load path
Encoding.const_set(:UNICODE_VERSION, "17.0.0".freeze) unless Encoding.const_defined?(:UNICODE_VERSION)
unless Encoding.respond_to?(:__por_names)
  def Encoding.__por_names
    {
      GB18030: "GB18030", ISO_8859_1: "ISO-8859-1", Windows_1252: "Windows-1252",
      Shift_JIS: "Shift_JIS", EUC_JP: "EUC-JP", UTF_16: "UTF-16", UTF_16BE: "UTF-16BE",
      UTF_16LE: "UTF-16LE", UTF_32: "UTF-32", UTF_32BE: "UTF-32BE", UTF_32LE: "UTF-32LE",
      ISO_2022_JP: "ISO-2022-JP", Windows_31J: "Windows-31J",
      UCS_2BE: "UCS-2BE", UCS_4LE: "UCS-4LE", UTF_7: "UTF-7", UTF8_MAC: "UTF8-MAC",
      ISO_8859_15: "ISO-8859-15", Windows_1251: "Windows-1251", KOI8_R: "KOI8-R",
      Big5: "Big5", GBK: "GBK", EUC_KR: "EUC-KR", CP932: "Windows-31J", SJIS: "Shift_JIS",
    }
  end

  # any other constant-looking name is taken as an encoding name too
  # (UCS_4BE -> "UCS-4BE"); a String is all an encoding is on mruby
  def Encoding.const_missing(name)
    value = __por_names[name]
    value = name.to_s.tr("_", "-") if value.nil? && name.to_s =~ /\A[A-Z][A-Z0-9_]*\z/
    raise NameError, "uninitialized constant Encoding::#{name}" unless value
    const_set(name, value.freeze)
  end
end

# An encoding is a name String on mruby, so Encoding#ascii_compatible? and
# Encoding#name land on String. Both of mruby's encodings are ASCII compatible.
class String
  def ascii_compatible?
    !start_with?("UTF-16", "UTF-32")
  end unless method_defined?(:ascii_compatible?)

  def name
    self
  end unless method_defined?(:name)

  # Encoding#dummy?: UTF-7 and the BOM-less UTF-16/UTF-32 are the dummies
  # (stdlib ERB checks its template's encoding)
  def dummy?
    self == "UTF-7" || self == "UTF-16" || self == "UTF-32"
  end unless method_defined?(:dummy?)
end

# CRuby's encoding exception hierarchy. mruby raises ArgumentError where
# CRuby raises these, so nothing here raises them yet, but code names them in
# rescue clauses (Active Record's encryptor lists EncodingError).
unless Object.const_defined?(:EncodingError)
  class EncodingError < StandardError; end
  Encoding.const_set(:CompatibilityError, Class.new(EncodingError))
  Encoding.const_set(:ConverterNotFoundError, Class.new(EncodingError))
  Encoding.const_set(:InvalidByteSequenceError, Class.new(EncodingError))
  Encoding.const_set(:UndefinedConversionError, Class.new(EncodingError))
end

# String#force_encoding("US-ASCII") raises in mruby-encoding; CRuby reads
# such a string a byte at a time, so it is taken as ASCII-8BIT. Sent
# upstream (mruby/mruby, force-encoding-us-ascii).
unless ("".dup.force_encoding("US-ASCII") rescue false)
  class String
    alias __por_force_encoding force_encoding

    def force_encoding(enc)
      name = enc.to_s
      if name.casecmp?("US-ASCII") || name.casecmp?("ASCII")
        return __por_force_encoding(Encoding::ASCII_8BIT)
      end
      __por_force_encoding(enc)
    end
  end
end

# String#encode and #encode! between the two encodings mruby has, and
# US-ASCII. With no target the string stays as it is (no
# Encoding.default_internal). Characters the target cannot hold raise
# Encoding::UndefinedConversionError unless undef: :replace; a byte that is
# no UTF-8 is scrubbed with invalid: :replace. Any other target is
# Encoding::ConverterNotFoundError. Candidate for mruby-encoding.
unless "".respond_to?(:encode)
  class String
    def encode(to = nil, from = nil, **opts)
      dup.encode!(to, from, **opts)
    end

    def encode!(to = nil, from = nil, **opts)
      return self if to.nil?
      to_name = to.to_s.upcase
      from_name = (from || encoding).to_s.upcase
      to_name = "ASCII-8BIT" if to_name == "BINARY"
      from_name = "ASCII-8BIT" if from_name == "BINARY"
      unless ["UTF-8", "ASCII-8BIT", "US-ASCII", "ASCII"].include?(to_name)
        raise Encoding::ConverterNotFoundError, "code converter not found (#{from_name} to #{to_name})"
      end
      rep = opts[:replace]
      if to_name == "UTF-8"
        if from_name == "UTF-8"
          replace(scrub(rep || "�")) if opts[:invalid] == :replace
          return self
        end
        # from a binary string: only its ASCII bytes are characters
        __por_force_ascii_bytes(from_name, to_name, opts[:undef] == :replace, rep || "�")
        return force_encoding(Encoding::UTF_8)
      end
      if from_name == "UTF-8"
        replace(scrub(rep || "?")) if opts[:invalid] == :replace
        __por_force_ascii_bytes(from_name, to_name, opts[:undef] == :replace, rep || "?")
      end
      force_encoding(Encoding::ASCII_8BIT)
    end

    # replace (or refuse) every character beyond ASCII
    def __por_force_ascii_bytes(from_name, to_name, replace, rep)
      return self if ascii_only?
      raise Encoding::UndefinedConversionError, "#{from_name} to #{to_name}" unless replace
      out = +""
      chars = from_name == "UTF-8" ? self.chars : self.dup.force_encoding(Encoding::ASCII_8BIT).bytes
      i = 0
      n = chars.size
      while i < n
        c = chars[i]
        if c.is_a?(Integer)
          out << (c < 0x80 ? c.chr : rep)
        else
          out << (c.ascii_only? ? c : rep)
        end
        i += 1
      end
      replace(out)
    end
  end
end

# Encoding.default_external (UTF-8, what mruby reads text as) and
# default_internal (nil: no transcoding), with their setters. Action View
# tags a template read as binary with default_external. Candidate for
# mruby-encoding.
module Encoding
  unless respond_to?(:default_external)
    @__por_default_external = Encoding::UTF_8
    @__por_default_internal = nil

    def self.default_external
      @__por_default_external
    end

    def self.default_external=(enc)
      @__por_default_external = enc.to_s
    end

    def self.default_internal
      @__por_default_internal
    end

    def self.default_internal=(enc)
      @__por_default_internal = enc && enc.to_s
    end
  end
end
