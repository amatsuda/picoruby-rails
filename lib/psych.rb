# psych: picoruby-yaml's YAML, which picoruby_on_rails/psych names Psych at boot.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
