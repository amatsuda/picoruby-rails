# Nokogiri, the name only. It is a C extension (libxml2); rails-dom-testing
# requires it when Action Dispatch's test cases load, and uses it only in
# the DOM assertions (assert_dom, assert_select), which raise here.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
module Nokogiri
  def self.const_missing(name)
    raise NotImplementedError, "Nokogiri::#{name}: Nokogiri is a C extension, not in PicoRuby"
  end
end
