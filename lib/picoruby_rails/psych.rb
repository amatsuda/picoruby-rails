# YAML is Psych in CRuby, and Rails names Psych directly (Psych::VERSION,
# Psych::SyntaxError, Psych::Coder). picoruby-yaml's YAML is defined at
# boot with Psych's loading and dumping methods, keywords, errors and tag
# tables, and keeps its own name only; this names it Psych as well.
# VERSION is no psych's: it keeps Active Record's YAML column coder off
# what psych 5.1 added.
Psych = YAML unless Object.const_defined?(:Psych)
YAML::VERSION = "0.0.0-picoruby-rails" unless YAML.const_defined?(:VERSION)
