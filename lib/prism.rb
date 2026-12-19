# Prism, the name only. It is a C extension; Rails requires it with its
# test tasks (rails/test_unit/test_parser), which every rake run loads,
# and parses a test file only to run a test by its line number
# (`rails test file:line`). That one use raises.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
module Prism
  def self.parse_file(_path)
    raise NotImplementedError, "Prism is a C extension, not in PicoRuby"
  end
end
