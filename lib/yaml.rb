# yaml: YAML is Psych in CRuby. picoruby-yaml defines a YAML module of its
# own at boot, so that one is kept and given what Psych adds (the tag
# tables, safe_load and friends). See lib/psych.rb.
require "psych"

if Object.const_defined?(:YAML) && YAML != Psych
  module YAML
    class << self
      # picoruby-yaml's own, kept for Psych to parse with
      alias __por_backend_load load
      def load(yaml, **opts) = Psych.load(yaml, **opts)
      def load_file(path, **opts) = Psych.load_file(path, **opts)
      def load_tags = Psych.load_tags
      def dump_tags = Psych.dump_tags
      def add_tag(tag, klass) = Psych.add_tag(tag, klass)
      def safe_load(yaml, **opts) = Psych.safe_load(yaml, **opts)
      def unsafe_load(yaml, **opts) = Psych.unsafe_load(yaml, **opts)
      def safe_load_file(path, **opts) = Psych.safe_load_file(path, **opts)
      def unsafe_load_file(path, **opts) = Psych.unsafe_load_file(path, **opts)
      def safe_dump(obj, io = nil, **opts) = Psych.safe_dump(obj, io, **opts)
    end
  end
else
  YAML = Psych
end
