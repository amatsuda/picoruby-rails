# String#unicode_normalize over CRuby's pure-Ruby unicode_normalize library
# (on the load path from the stdlib directory). The tables are compiled on
# first use; they are large regexps, which is why the regexp engine's class
# storage was widened for them.
require "picoruby_on_rails/ractor"

module PicoRubyOnRails
  module UnicodeNormalize
    def self.load
      return if @loaded
      require "unicode_normalize/normalize"
      ::UnicodeNormalize.const_set(:Ractor, RactorStub) unless Object.const_defined?(:Ractor)
      @loaded = true
    end
  end
end

class String
  unless method_defined?(:unicode_normalize)
    def unicode_normalize(form = :nfc)
      PicoRubyOnRails::UnicodeNormalize.load
      ::UnicodeNormalize.normalize(self, form)
    end

    def unicode_normalize!(form = :nfc)
      replace(unicode_normalize(form))
    end

    def unicode_normalized?(form = :nfc)
      PicoRubyOnRails::UnicodeNormalize.load
      ::UnicodeNormalize.normalized?(self, form)
    end
  end
end
