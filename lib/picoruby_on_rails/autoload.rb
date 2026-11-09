# Module#autoload for PicoRuby, built on const_missing.
#
# PicoRuby (mruby) has no autoload. Rack, Zeitwerk and every Rails framework
# register constants with autoload, so this records each (module, name) pair
# and requires the file the first time the constant is referenced.
#
# Candidate for PicoRuby itself: a const_missing-based autoload is cheap and
# needs no VM support.
class Module
  AUTOLOAD_TABLE = {} # {Module => {Symbol => String}}
  # One list per file being required: the autoloads it registered,
  # [[Module, Symbol], ...], checked for shadowing once the file is in.
  AUTOLOAD_REGISTERED = []

  def autoload(name, path)
    name = name.to_sym
    table = AUTOLOAD_TABLE[self] ||= {}
    table[name] = path
    if AUTOLOAD_REGISTERED.empty?
      Module.__por_fire_if_shadowed(self, name)
    else
      AUTOLOAD_REGISTERED.last << [self, name]
      Module.__por_place_if_shadowed(self, name, path)
    end
    nil
  end

  # A name already shadowed when its autoload is registered inside a file
  # that goes on to use it (`register :erb, ERB.new` in Action View's
  # handlers.rb, where ::ERB exists) would resolve to the outer constant
  # before the file is done. A placeholder in the module takes the lookup
  # instead; its first method call loads the file, as CRuby's autoload does
  # on first use, and hands the call on.
  class AutoloadPlaceholder < BasicObject
    def initialize(mod, name)
      @mod = mod
      @name = name
    end

    def method_missing(m, *args, **kw, &blk)
      ::Module.__por_fire(@mod, @name)
      @mod.const_get(@name).__send__(m, *args, **kw, &blk)
    end

    def respond_to_missing?(m, priv = false)
      true
    end
  end
  PLACEHOLDERS = {} # {path => [Module, Symbol]}

  def self.__por_place_if_shadowed(mod, name, path)
    return if mod.const_defined?(name, false)
    parents = __por_lexical_parents(mod)
    parents << Object unless mod == Object
    # an ancestor holding the name shadows it too: Rails::Engine::Configuration
    # is pending while Rails::Railtie::Configuration, of the superclass, exists
    parents.concat(mod.ancestors[1..]) if mod.respond_to?(:ancestors)
    i = 0
    while i < parents.size
      if parents[i].const_defined?(name, false)
        mod.const_set(name, AutoloadPlaceholder.new(mod, name))
        PLACEHOLDERS[path] = [mod, name]
        return
      end
      i += 1
    end
  end

  # Take the placeholder for mod::name out before its file is required
  def self.__por_unplace(mod, name)
    return unless mod.const_defined?(name, false)
    if AutoloadPlaceholder === mod.const_get(name)
      mod.__send__(:remove_const, name)
      keys = PLACEHOLDERS.keys
      i = 0
      while i < keys.size
        PLACEHOLDERS.delete(keys[i]) if PLACEHOLDERS[keys[i]] == [mod, name]
        i += 1
      end
    end
  end

  # A require of a placeholder's file by another way than the autoload
  def self.__por_unplace_path(name)
    return if PLACEHOLDERS.empty?
    path = name.to_s.sub(/\.rb\z/, "")
    keys = PLACEHOLDERS.keys
    i = 0
    while i < keys.size
      k = keys[i]
      if path == k || path.end_with?("/#{k}")
        pair = PLACEHOLDERS[k]
        __por_unplace(pair[0], pair[1])
      end
      i += 1
    end
  end

  def autoload?(name, _inherit = true)
    table = AUTOLOAD_TABLE[self]
    table && table[name.to_sym]
  end

  # Resolve a constant that was registered with autoload on `mod`, on one of
  # its ancestors, or on one of its lexical parents. const_missing does not
  # see the lexical scope, so the parents are taken from Module#name
  # ("A::B::C" -> A::B, A), which is right for the usual nesting.
  def self.__por_autoload_const(mod, name)
    mods = [mod]
    mods.concat(mod.ancestors) if mod.respond_to?(:ancestors)
    mods.concat(__por_lexical_parents(mod))
    mods << Object
    i = 0
    while i < mods.size
      m = mods[i]
      table = AUTOLOAD_TABLE[m]
      if table && (path = table[name])
        table.delete(name)
        __por_unplace(m, name)
        require path
        __por_fire_nested(m, name)
        return m.const_get(name) if m.const_defined?(name)
        raise NameError, "uninitialized constant #{m}::#{name} (autoload from #{path} did not define it)"
      end
      i += 1
    end
    # CRuby fires a pending autoload when `module X` reopens X. Here a module
    # reopened by another file first (I18n::Backend, from i18n/backend/fallbacks)
    # still has its own file pending; load it now and look again.
    return __por_autoload_const(mod, name) if __por_fire_pending(mod)
    nil
  end

  def self.__por_lexical_parents(mod)
    name = mod.name
    return [] unless name
    parts = name.split("::")
    parts.pop
    parents = []
    while parts.size > 0
      parent = __por_const_path(parts)
      parents << parent if parent
      parts.pop
    end
    parents
  end

  # The module a name path stands for, or nil when a segment is not defined
  def self.__por_const_path(parts)
    mod = Object
    i = 0
    while i < parts.size
      return nil unless mod.const_defined?(parts[i])
      mod = mod.const_get(parts[i])
      i += 1
    end
    mod
  end

  # Require the file autoload registered for `mod` itself, if one is still
  # pending under its parent. Returns true when a file was loaded.
  def self.__por_fire_pending(mod)
    name = mod.name
    return false unless name
    parts = name.split("::")
    base = parts.pop.to_sym
    parent = __por_const_path(parts)
    return false unless parent
    table = AUTOLOAD_TABLE[parent]
    path = table && table[base]
    return false unless path
    table.delete(base)
    __por_unplace(parent, base)
    require path
    true
  end

  # A pending autoload never shadows anything here: the VM finds a constant
  # of the same name in an enclosing module before const_missing runs, where
  # CRuby would have fired the inner autoload (ActiveRecord::QueryCache, a
  # Class, against ActiveRecord::ConnectionAdapters::QueryCache, a Module).
  # So once the outer constant exists, load the inner file. Not while the
  # registering file is still loading, though: that file may not have
  # defined what the autoloaded one needs yet (ActiveSupport::JSON).
  #
  # The other half of CRuby's behaviour: `module X` with an autoload pending
  # for X loads that file first. Here the keyword just makes an empty X (a
  # file of ActiveRecord::Scoping::Named creates ActiveRecord::Scoping), so
  # const_missing never fires and scoping.rb, with its `included` block,
  # never runs. Once a require is done, fire every autoload whose constant
  # now exists, unless its file is still loading further up.
  AUTOLOAD_LOADING = []

  def self.__por_require_enter(name = nil)
    __por_unplace_path(name) if name
    AUTOLOAD_REGISTERED << []
    AUTOLOAD_LOADING << name.to_s.sub(/\.rb\z/, "")
  end

  # `completed` is false when the require raised: the stacks unwind, and
  # nothing more is loaded, which could raise in turn and hide the error.
  def self.__por_require_leave(completed = true)
    regs = AUTOLOAD_REGISTERED.pop
    AUTOLOAD_LOADING.pop
    return unless completed
    i = 0
    while i < regs.size
      __por_fire_if_shadowed(regs[i][0], regs[i][1])
      i += 1
    end
    __por_fire_defined
  end

  def self.__por_fire_defined
    mods = AUTOLOAD_TABLE.keys
    i = 0
    while i < mods.size
      mod = mods[i]
      table = AUTOLOAD_TABLE[mod]
      names = table.keys
      j = 0
      while j < names.size
        name = names[j]
        path = table[name]
        if path && mod.const_defined?(name, false) && !__por_loading?(path) &&
           !(AutoloadPlaceholder === mod.const_get(name))
          table.delete(name)
          require path
        end
        j += 1
      end
      i += 1
    end
  end

  def self.__por_loading?(path)
    path = path.sub(/\.rb\z/, "")
    loading = AUTOLOAD_LOADING
    i = 0
    while i < loading.size
      l = loading[i]
      return true if l == path || l.end_with?("/#{path}")
      i += 1
    end
    false
  end

  def self.__por_fire_if_shadowed(mod, name)
    table = AUTOLOAD_TABLE[mod]
    return unless table && table[name]
    parents = __por_lexical_parents(mod)
    parents << Object unless mod == Object
    i = 0
    while i < parents.size
      if parents[i].const_defined?(name, false)
        __por_fire(mod, name)
        return
      end
      i += 1
    end
  end

  # After `outer::name` is autoloaded, fire the same name pending in modules
  # nested inside outer, and in its subclasses: the loaded constant would
  # shadow theirs from now on (Rails::Engine::Configuration, pending, behind
  # Rails::Railtie::Configuration of the superclass), where CRuby finds their
  # own autoload first.
  def self.__por_fire_nested(outer, name)
    prefix = outer == Object ? "" : "#{outer.name}::"
    mods = AUTOLOAD_TABLE.keys
    i = 0
    while i < mods.size
      m = mods[i]
      table = AUTOLOAD_TABLE[m]
      nested = (mn = m.name) && mn.start_with?(prefix)
      sub = !nested && m.respond_to?(:ancestors) && m.ancestors.include?(outer)
      if m != outer && table[name] && (nested || sub)
        __por_fire(m, name)
      end
      i += 1
    end
  end

  def self.__por_fire(mod, name)
    table = AUTOLOAD_TABLE[mod]
    path = table && table.delete(name)
    __por_unplace(mod, name)
    require path if path
  end

  def const_missing(name)
    found = Module.__por_autoload_const(self, name)
    return found unless found.nil?
    raise NameError, "uninitialized constant #{self == Object ? "" : "#{self}::"}#{name}"
  end
end

module Kernel
  def autoload(name, path)
    Object.autoload(name, path)
  end

  def autoload?(name, inherit = true)
    Object.autoload?(name, inherit)
  end
end

# The reverse shadowing: inside `class ActiveRecord::Base`, `include
# Callbacks` must find ActiveRecord::Callbacks through the lexical scope,
# where its autoload is pending; mruby goes on to Base's ancestors and finds
# ActiveModel::Validations::Callbacks instead. include, prepend and extend
# see the module they were handed: when a module of the same name is still
# pending in the receiver's lexical scope, load it and take that one.
# Only a module that one of the receiver's ancestors holds under that name
# is swapped: that is how the lookup went wrong.
class Module
  def self.__por_lexical_module(scope, mod)
    return mod unless mod.is_a?(Module) && scope.is_a?(Module)
    mn = mod.name
    return mod unless mn
    base = mn.split("::").last.to_sym
    holder = __por_ancestor_holding(scope, base, mod)
    return mod unless holder
    site = __por_caller_site
    return mod unless site && site[1] =~ /(?:\A|[^:\w])#{base}\b(?!::)/
    # Called from the holder's own file, as in a Concern's included block
    # (`include Serialization` in ActiveRecord::AttributeMethods), the
    # lexical scope is the holder and the lookup was right.
    return mod if __por_file_of?(holder, site[0])
    cands = [scope]
    cands.concat(__por_lexical_parents(scope))
    i = 0
    while i < cands.size
      c = cands[i]
      return mod if c.const_defined?(base, false)
      table = AUTOLOAD_TABLE[c]
      if table && table[base]
        __por_fire(c, base)
        r = c.const_defined?(base, false) ? c.const_get(base) : mod
        $stderr.puts "POR swap #{scope}: #{mod} -> #{r}" if $__por_debug
        return r
      end
      i += 1
    end
    mod
  end

  # The ancestor of scope through which an unqualified `base` resolves to
  # mod, or nil. A module handed over by other means (Concern including its
  # dependencies, an explicit ActiveModel::Validations) is left alone.
  def self.__por_ancestor_holding(scope, base, mod)
    anc = scope.ancestors
    i = 0
    while i < anc.size
      a = anc[i]
      return a if a.const_defined?(base, false) && a.const_get(base).equal?(mod)
      i += 1
    end
    nil
  end

  # [path, source line] of the first frame outside this file: the line that
  # called include/extend/prepend, which names the module bare (`include
  # Callbacks`) or by a path (`include ActiveModel::Validations::Callbacks`,
  # which an ancestor may hold under the same name). nil when unreadable.
  def self.__por_caller_site
    frames = caller
    i = 0
    while i < frames.size
      f = frames[i]
      unless f.include?("picoruby_on_rails/autoload.rb")
        parts = f.split(":")
        line = __por_source_line(parts[0], parts[1].to_i)
        return line ? [parts[0], line] : nil
      end
      i += 1
    end
    nil
  end

  # Is path the file that defines mod by the usual layout
  # (ActiveRecord::AttributeMethods in .../active_record/attribute_methods.rb)?
  def self.__por_file_of?(mod, path)
    mn = mod.name
    return false unless mn
    under = mn.gsub("::", "/").gsub(/([A-Z]+)([A-Z][a-z])/, '\\1_\\2').gsub(/([a-z\d])([A-Z])/, '\\1_\\2').downcase
    path.end_with?("/#{under}.rb")
  end

  SOURCE_LINES = {}

  def self.__por_source_line(path, lineno)
    lines = SOURCE_LINES[path] ||= (File.file?(path) ? File.read(path).split("\n") : [])
    lines[lineno - 1]
  end

  def self.__por_lexical_modules(scope, mods)
    out = []
    i = 0
    while i < mods.size
      out << __por_lexical_module(scope, mods[i])
      i += 1
    end
    out
  end

  alias __por_include_before_autoload include
  def include(*mods)
    __por_include_before_autoload(*Module.__por_lexical_modules(self, mods))
  end

  alias __por_prepend_before_autoload prepend
  def prepend(*mods)
    __por_prepend_before_autoload(*Module.__por_lexical_modules(self, mods))
  end
end

module Kernel
  alias __por_extend_before_autoload extend
  def extend(*mods)
    mods = Module.__por_lexical_modules(self, mods) if is_a?(Module)
    __por_extend_before_autoload(*mods)
  end
end
