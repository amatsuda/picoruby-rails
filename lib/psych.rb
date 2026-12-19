# psych: picoruby-yaml's YAML, which picoruby_rails/psych names Psych at boot.
unless RUBY_ENGINE == "mruby"
  require "picoruby_rails/pass_through"
  PicoRubyRails.pass_through(__FILE__)
  return
end
