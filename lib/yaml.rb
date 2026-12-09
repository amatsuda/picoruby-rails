# yaml: YAML is Psych in CRuby. picoruby-yaml's YAML (built in, defined at
# boot) has Psych's loading and dumping methods, keywords, errors and tag
# tables; this names it Psych as well. VERSION is no psych's: it keeps
# Active Record's YAML column coder off what psych 5.1 added.
Psych = YAML unless Object.const_defined?(:Psych)
YAML::VERSION = "0.0.0-por" unless YAML.const_defined?(:VERSION)
YAML::LIBYAML_VERSION = "0.0.0" unless YAML.const_defined?(:LIBYAML_VERSION)
