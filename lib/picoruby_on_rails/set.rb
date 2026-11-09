# Minimal Set over a Hash. PicoRuby has no Set.
class Set
  include Enumerable

  def initialize(enum = nil)
    @hash = {}
    merge(enum) if enum
  end

  def self.[](*items); new(items); end

  def add(item); @hash[item] = true; self; end
  alias << add
  def add?(item); @hash.key?(item) ? nil : add(item); end
  def delete(item); @hash.delete(item); self; end
  def include?(item); @hash.key?(item); end
  alias member? include?
  alias === include?
  def size; @hash.size; end
  alias length size
  def empty?; @hash.empty?; end
  def to_a; @hash.keys; end
  def to_set; self; end
  def dup; Set.new(to_a); end
  def clear; @hash.clear; self; end
  def freeze; @hash.freeze; super; end

  def merge(enum)
    # Set is a thin Hash wrapper; indexed traversal is not available for an
    # arbitrary enumerable, so each is used here.
    enum.each { |item| add(item) }
    self
  end

  def each(&block)
    @hash.each_key(&block)
    self
  end

  def |(other); dup.merge(other); end
  alias union |
  alias + |
  def -(other); s = dup; other.each { |x| s.delete(x) }; s; end
  alias difference -
  def &(other); s = Set.new; other.each { |x| s.add(x) if include?(x) }; s; end
  alias intersection &
  def subset?(other); all? { |x| other.include?(x) }; end
  def superset?(other); other.all? { |x| include?(x) }; end
  def ==(other); other.is_a?(Set) && size == other.size && subset?(other); end
  def hash; @hash.keys.hash; end
  alias eql? ==
  def inspect; "#<Set: {#{to_a.map(&:inspect).join(", ")}}>"; end
  alias to_s inspect
end

module Enumerable
  def to_set; Set.new(self); end
end
