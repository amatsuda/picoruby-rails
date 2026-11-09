# include / extend / prepend go through append_features / extend_object /
# prepend_features, as in CRuby. mruby's C implementations call only the
# notification hooks (included, extended, prepended) and never the feature
# hooks, so a module that overrides append_features to do its own setup,
# as ActiveSupport::Concern does, is silently included as a plain module.
# Candidate for mruby: src/class.c mrb_mod_include and friends.
class Module
  alias __por_include_c include
  alias __por_prepend_c prepend

  # the default feature hooks are the plain inclusion, which also fires
  # the notification hook as CRuby's do
  def append_features(base)
    base.__send__(:__por_include_c, self)
    self
  end

  def prepend_features(base)
    base.__send__(:__por_prepend_c, self)
    self
  end

  def extend_object(obj)
    obj.__send__(:__por_extend_c, self)
    obj
  end

  def include(*mods)
    i = mods.size - 1
    while i >= 0
      mods[i].append_features(self)
      i -= 1
    end
    self
  end

  def prepend(*mods)
    i = mods.size - 1
    while i >= 0
      mods[i].prepend_features(self)
      i -= 1
    end
    self
  end
end

module Kernel
  alias __por_extend_c extend

  def extend(*mods)
    i = mods.size - 1
    while i >= 0
      mods[i].extend_object(self)
      i -= 1
    end
    self
  end
end
