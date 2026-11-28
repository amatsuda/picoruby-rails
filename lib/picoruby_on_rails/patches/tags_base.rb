# ActionView::Helpers::Tags::Base#initialize reads Regexp.last_match after
# an `if` that may run no match, counting on $~ being local to the method
# (nil there). A PicoRuby whose $~ is one global hands it a match from
# anywhere before, and every field becomes an indexed one ("object[]
# naming"). Clearing $~ first gives the method the $~ it expects.
#
# picoruby-regexp keeps $~ per method scope on the mruby VM (frame-local $~,
# notes/patches/0011): a match in a callee stays there. This loads only
# where that is not so, and the file can go once PicoRuby's master has it.
module PicoRubyOnRails
  module TagsBaseLastMatch
    def self.frame_local_last_match?
      match_in_callee
      $~.nil?
    end

    def self.match_in_callee
      "probe" =~ /probe/
    end

    def initialize(*args, **kwargs, &block)
      $~ = nil
      super
    end
  end
end

unless PicoRubyOnRails::TagsBaseLastMatch.frame_local_last_match?
  ActionView::Helpers::Tags::Base.prepend(PicoRubyOnRails::TagsBaseLastMatch)
end
