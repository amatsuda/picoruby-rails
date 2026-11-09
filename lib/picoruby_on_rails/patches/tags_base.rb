# ActionView::Helpers::Tags::Base#initialize reads Regexp.last_match after
# an `if` that may run no match, counting on $~ being local to the method
# (nil there). PicoRuby's $~ is one global, so a match from anywhere before
# turned every field into an indexed one ("object[] naming"). Clearing $~
# first gives the method the $~ it expects. Not for upstream: the real fix
# is a frame-local $~ in picoruby-regexp.
module PicoRubyOnRails
  module TagsBaseLastMatch
    def initialize(*args, **kwargs, &block)
      $~ = nil
      super
    end
  end
end
ActionView::Helpers::Tags::Base.prepend(PicoRubyOnRails::TagsBaseLastMatch)
