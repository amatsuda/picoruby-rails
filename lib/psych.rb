# Psych for PicoRuby. Shim: CRuby's psych is a C extension over libyaml.
# picoruby-yaml supplies a small YAML.load/dump; Psych delegates to it and
# adds the tag tables libraries register into at load time (Rails does
# for TimeWithZone), the safe_* names and the error classes.
module Psych
  VERSION = "0.0.0-por"
  LIBYAML_VERSION = "0.0.0"

  class Exception < RuntimeError; end
  class BadAlias < Exception; end
  class DisallowedClass < Exception; end
  class SyntaxError < Exception; end
  class AliasesNotEnabled < BadAlias; end

  @load_tags = {}
  @dump_tags = {}

  class << self
    attr_accessor :load_tags, :dump_tags

    def add_tag(tag, klass)
      @load_tags[tag] = klass.name
      @dump_tags[klass] = tag
    end

    def remove_type(type_tag)
      @load_tags.delete(type_tag)
    end

    def __backend
      Object.const_defined?(:YAML) && YAML != Psych && YAML.respond_to?(:load) ? YAML : nil
    end

    # symbolize_names: and freeze: as Psych takes them (I18n asks for both);
    # the other options are taken as given
    def load(yaml, symbolize_names: false, freeze: false, **_opts)
      backend = __backend or raise NotImplementedError, "YAML.load is not available on PicoRuby"
      s = yaml.respond_to?(:read) ? yaml.read : yaml.to_s
      data = backend.respond_to?(:__por_backend_load) ? backend.__por_backend_load(s) : backend.load(s)
      data = __symbolize(data) if symbolize_names
      data = __deep_freeze(data) if freeze
      data
    end

    def __symbolize(obj)
      if obj.is_a?(Hash)
        h = {}
        obj.each { |k, v| h[k.respond_to?(:to_sym) ? k.to_sym : k] = __symbolize(v) }
        h
      elsif obj.is_a?(Array)
        obj.map { |v| __symbolize(v) }
      else
        obj
      end
    end

    def __deep_freeze(obj)
      if obj.is_a?(Hash)
        obj.each_value { |v| __deep_freeze(v) }
      elsif obj.is_a?(Array)
        obj.each { |v| __deep_freeze(v) }
      end
      obj.freeze
    end

    def safe_load(yaml, **opts)
      load(yaml, **opts)
    end

    def unsafe_load(yaml, **opts)
      load(yaml, **opts)
    end

    def load_file(path, **opts)
      load(File.read(path), **opts)
    end

    def safe_load_file(path, **opts)
      load_file(path, **opts)
    end

    def unsafe_load_file(path, **opts)
      load_file(path, **opts)
    end

    def dump(obj, io = nil, **_opts)
      backend = __backend or raise NotImplementedError, "YAML.dump is not available on PicoRuby"
      text = backend.dump(obj)
      if io
        io.write(text)
        io
      else
        text
      end
    end

    def safe_dump(obj, io = nil, **opts)
      dump(obj, io, **opts)
    end

    def to_json(obj)
      obj.to_json
    end
  end
end
