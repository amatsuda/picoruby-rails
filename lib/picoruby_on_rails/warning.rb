# The core Warning module: the categories, with their CRuby defaults,
# turned on and off by Warning[] and Warning[]=, and Warning#warn, which
# writes the message to $stderr. minitest sets Warning[:deprecated] when
# it loads. PicoRuby has no Warning.
module Warning
  CATEGORY_DEFAULTS = {
    deprecated: false, experimental: true, performance: false, strict_unused_block: false
  }
  @categories = CATEGORY_DEFAULTS.dup

  def self.categories
    CATEGORY_DEFAULTS.keys
  end

  def self.[](category)
    __check(category)
    @categories[category]
  end

  def self.[]=(category, value)
    __check(category)
    @categories[category] = value ? true : false
  end

  def self.__check(category)
    raise TypeError, "wrong argument type #{category.class} (expected Symbol)" unless Symbol === category
    raise ArgumentError, "unknown category: #{category}" unless CATEGORY_DEFAULTS.key?(category)
  end

  def warn(message, category: nil)
    raise TypeError, "wrong argument type #{message.class} (expected String)" unless String === message
    $stderr.write(message)
    nil
  end
  extend self
end
