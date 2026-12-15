# Symbol#id2name, the oldest spelling of Symbol#to_s: the drb gem writes a
# method name on the wire as msg_id.id2name. mruby has it from
# mruby/mruby#8046.
unless Symbol.method_defined?(:id2name)
  class Symbol
    alias id2name to_s
  end
end
