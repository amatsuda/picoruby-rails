# StringScanner over Regexp#match. Shim: CRuby's strscan is a C extension.
class StringScanner
  attr_reader :string, :matched
  attr_accessor :pos

  def initialize(string)
    @string = string
    @pos = 0
    @matched = nil
    @last_match = nil
  end

  def string=(s)
    @string = s
    reset
  end

  def reset
    @pos = 0
    @matched = nil
    @last_match = nil
    self
  end

  def terminate
    @pos = @string.bytesize
    @matched = nil
    self
  end

  def eos?
    @pos >= @string.bytesize
  end

  def rest
    @string.byteslice(@pos, @string.bytesize - @pos) || ""
  end

  def rest_size
    @string.bytesize - @pos
  end

  def charpos
    @string.byteslice(0, @pos).size
  end

  def scan(pattern)
    do_scan(pattern, true, true, true)
  end

  def scan_until(pattern)
    do_scan(pattern, true, true, false)
  end

  def skip(pattern)
    do_scan(pattern, true, false, true)
  end

  def skip_until(pattern)
    do_scan(pattern, true, false, false)
  end

  def match?(pattern)
    do_scan(pattern, false, false, true)
  end

  def check(pattern)
    do_scan(pattern, false, true, true)
  end

  def check_until(pattern)
    do_scan(pattern, false, true, false)
  end

  def exist?(pattern)
    do_scan(pattern, false, false, false)
  end

  def getch
    return nil if eos?
    c = rest[0]
    @matched = c
    @pos += c.bytesize
    c
  end

  def get_byte
    return nil if eos?
    c = @string.byteslice(@pos, 1)
    @matched = c
    @pos += 1
    c
  end

  def peek(len)
    @string.byteslice(@pos, len) || ""
  end

  def unscan
    raise "unscan error" unless @matched
    @pos = @prev_pos
    @matched = nil
    self
  end

  def [](i)
    m = @last_match
    m ? m[i] : nil
  end

  def pre_match
    @last_match ? @string.byteslice(0, @prev_pos) + @last_match.pre_match : nil
  end

  def post_match
    @last_match ? @last_match.post_match : nil
  end

  def matched?
    !@matched.nil?
  end

  def matched_size
    @matched ? @matched.bytesize : nil
  end

  def captures
    @last_match ? @last_match.captures : nil
  end

  def inspect
    eos? ? "#<StringScanner fin>" : "#<StringScanner #{@pos}/#{@string.bytesize} @ #{rest[0, 5].inspect}...>"
  end

def rest?
  !eos?
end

def beginning_of_line?
  @pos == 0 || @string.getbyte(@pos - 1) == 10
end
alias bol? beginning_of_line?

def concat(str)
  @string << str
  self
end
alias << concat

def size
  @last_match ? @last_match.size : nil
end

def values_at(*indexes)
  return nil unless @last_match
  indexes.map { |i| @last_match[i] }
end

def named_captures
  @last_match ? @last_match.named_captures : {}
end

def peek_byte
  @string.getbyte(@pos)
end

def scan_byte
  return nil if eos?
  b = @string.getbyte(@pos)
  @prev_pos = @pos
  @matched = @string.byteslice(@pos, 1)
  @pos += 1
  b
end

alias pointer pos
alias pointer= pos=

def fixed_anchor?
  false
end

def scan_full(pattern, advance, return_string)
  do_scan(pattern, advance, return_string, true)
end

def search_full(pattern, advance, return_string)
  do_scan(pattern, advance, return_string, false)
end

def integer_at(i)
  v = self[i]
  v && v.to_i
end

# an Integer at the scan pointer, in base 10 or 16, as CRuby's
def scan_integer(base: 10)
  re = base == 16 ? /[+-]?(?:0x)?\h+/i : /[+-]?\d+/
  s = scan(re)
  s && s.delete("_").to_i(base)
end

  private

  def do_scan(pattern, advance, return_string, anchored)
    r = rest
    if pattern.is_a?(String)
      if anchored
        idx = r.start_with?(pattern) ? 0 : nil
      else
        idx = r.index(pattern)
      end
      return nil unless idx
      matched = r.byteslice(0, idx + pattern.bytesize)
      @last_match = nil
    else
      m = pattern.match(r)
      return nil unless m
      return nil if anchored && m.begin(0) != 0
      matched = r.byteslice(0, r[0, m.end(0)].bytesize)
      @last_match = m
    end
    @prev_pos = @pos
    @matched = anchored ? matched : matched.byteslice(matched.bytesize - (pattern.is_a?(String) ? pattern.bytesize : (@last_match[0] || "").bytesize), matched.bytesize)
    @pos += matched.bytesize if advance
    return_string ? matched : matched.bytesize
  end
end
