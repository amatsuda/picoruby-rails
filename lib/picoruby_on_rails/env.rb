# ENV as CRuby's: PicoRuby's ENVClass has [], []=, delete and each. The rest
# is built on each. Candidate for PicoRuby.
class << ENV
  include Enumerable unless ancestors.include?(Enumerable)

  def to_h(&block)
    h = {}
    each { |k, v| h[k] = v }
    block ? h.to_h(&block) : h
  end

  def to_hash
    to_h
  end

  def keys
    to_h.keys
  end

  def values
    to_h.values
  end

  def key?(name)
    !self[name].nil?
  end
  alias has_key? key?
  alias include? key?
  alias member? key?

  def value?(value)
    to_h.value?(value)
  end
  alias has_value? value?

  def fetch(name, *default)
    v = self[name]
    return v unless v.nil?
    return yield(name) if block_given?
    return default[0] unless default.empty?
    raise KeyError, "key not found: #{name.inspect}"
  end

  def values_at(*names)
    names.map { |n| self[n] }
  end

  def slice(*names)
    h = {}
    names.each { |n| v = self[n]; h[n] = v unless v.nil? }
    h
  end

  def key(value)
    to_h.key(value)
  end

  def size
    to_h.size
  end
  alias length size

  def empty?
    size == 0
  end

  def each_pair(&block)
    each(&block)
  end

  def update(hash = nil, **kw)
    (hash || kw).each { |k, v| self[k.to_s] = v }
    self
  end
  alias merge! update

  def clear
    keys.each { |k| delete(k) }
    self
  end

  def assoc(name)
    v = self[name]
    v.nil? ? nil : [name, v]
  end

  # a Hash, as CRuby answers
  def select(&block)
    to_h.select(&block)
  end
  alias filter select

  def reject(&block)
    to_h.reject(&block)
  end

  def inspect
    to_h.inspect
  end

  def to_s
    "ENV"
  end
end
