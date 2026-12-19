# Encoding constants beyond mruby-encoding's UTF_8, ASCII_8BIT, US_ASCII and
# ASCII.
#
# mruby-encoding represents an encoding as its name String (Encoding::UTF_8
# is "UTF-8"). Code that merely names other encodings (Active Support's
# transliterate lists GB18030) gets the name String here.
# the version of CRuby's unicode_normalize tables on the load path, read
# from the check at their top (`Encoding::UNICODE_VERSION == "18.0.0"`), so
# that the tables load whichever CRuby they come from
unless Encoding.const_defined?(:UNICODE_VERSION)
  version = nil
  paths = $LOAD_PATH
  i = 0
  while version.nil? && i < paths.size
    tables = File.join(paths[i], "unicode_normalize", "tables.rb")
    i += 1
    next unless File.file?(tables)
    m = /UNICODE_VERSION == "([0-9.]+)"/.match(File.read(tables)[0, 400])
    version = m[1] if m
  end
  Encoding.const_set(:UNICODE_VERSION, (version || "17.0.0").freeze)
end
unless Encoding.respond_to?(:__picoruby_rails_names)
  def Encoding.__picoruby_rails_names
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
    value = __picoruby_rails_names[name]
    value = name.to_s.tr("_", "-") if value.nil? && name.to_s =~ /\A[A-Z][A-Z0-9_]*\z/
    raise NameError, "uninitialized constant Encoding::#{name}" unless value
    const_set(name, value.freeze)
  end

  # Encoding.name_list: the names and aliases known here (Rack's multipart
  # parser takes the set at load, to refuse a charset it does not know)
  def Encoding.name_list
    names = ["ASCII-8BIT", "BINARY", "UTF-8", "US-ASCII", "ASCII"]
    ours = __picoruby_rails_names.values
    i = 0
    n = ours.size
    while i < n
      names << ours[i] unless names.include?(ours[i])
      i += 1
    end
    names
  end

  # Encoding.find: the name as Encoding has it, matched without case;
  # ArgumentError for a name not in name_list, as CRuby
  def Encoding.find(name)
    name = name.to_s
    return name if name == "UTF-8" || name == "ASCII-8BIT"
    down = name.downcase
    return "ASCII-8BIT" if down == "binary" || down == "ascii-8bit"
    return "US-ASCII" if down == "ascii" || down == "us-ascii"
    names = name_list
    i = 0
    n = names.size
    while i < n
      return names[i] if names[i].downcase == down
      i += 1
    end
    raise ArgumentError, "unknown encoding name - #{name}"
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
