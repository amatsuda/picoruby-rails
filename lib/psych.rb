# psych: picoruby-yaml's YAML, which picoruby_on_rails/psych names Psych at boot.
unless RUBY_ENGINE == "mruby"
  require "picoruby_on_rails/pass_through"
  PicoRubyOnRails.pass_through(__FILE__)
  return
end
