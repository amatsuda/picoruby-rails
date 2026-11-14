# CRuby's Dir.children, Dir.entries, Dir.each_child and Dir.foreach take an
# encoding option, which FileUtils (chmod_R, rm_r, ...) passes. mruby-dir
# takes the path alone, and its names are UTF-8 or binary as they come, so
# the option is taken and ignored. Candidate for mruby-dir.
class Dir
  class << self
    [:children, :entries, :each_child, :foreach].each do |name|
      # an alias each, so the original stays callable
      orig = :"__por_#{name}"
      alias_method orig, name
      define_method(name) do |path, encoding: nil, &block|
        __send__(orig, path, &block)
      end
    end
  end
end
