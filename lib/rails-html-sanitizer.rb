# A stand-in for the rails-html-sanitizer gem, which needs Loofah and so
# Nokogiri, a C extension. It works on tags, not on a parsed document:
# allowed tags keep their allowed attributes (URL attributes only with
# http, https, mailto or a relative URL), other tags go and their text
# stays, comments and declarations go, and a stray < > or & is escaped.
# It does not balance tags. Conservative, and not a hardened sanitizer:
# for trying Rails on PicoRuby, not for untrusted input in production.
require "picoruby_on_rails/pass_through" unless RUBY_ENGINE == "mruby"
return PicoRubyOnRails.pass_through(__FILE__) unless RUBY_ENGINE == "mruby"
module Rails
  module HTML
    class Sanitizer
      def self.html5_support?
        false
      end

      # what config.load_defaults sets action_view.sanitizer_vendor to
      def self.best_supported_vendor
        Rails::HTML4::Sanitizer
      end

      TAG = %r{<(/?)([A-Za-z][A-Za-z0-9:-]*)((?:\s+[^\s=/>]+(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+))?)*)\s*(/?)>|<!--.*?-->|<![^>]*>|<\?[^>]*>}m
      ATTR = /([^\s=\/>]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?/
      URI_ATTRS = ["href", "src", "cite", "action", "longdesc", "xlink:href", "lowsrc"]
      SAFE_URI = %r{\A(?:(?:https?|mailto):|[^:/?#]*(?:[/?#]|\z))}i

      def sanitize(html, options = {})
        return nil if html.nil?
        out = +""
        pos = 0
        src = html.to_s
        src.scan(TAG) do
          m = Regexp.last_match
          out << escape_text(src[pos...m.begin(0)])
          pos = m.end(0)
          out << tag_for(m) if m[2] || keep_other?
        end
        out << escape_text(src[pos..])
        out
      end

      private

      # the tag as kept, or "" when it goes
      def tag_for(_m)
        ""
      end

      # whether a comment or declaration is kept
      def keep_other?
        false
      end

      def escape_text(text)
        text.gsub(/&(?!(?:[A-Za-z][A-Za-z0-9]*|#[0-9]+|#x[0-9A-Fa-f]+);)/, "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
      end

      def escape_attr(value)
        value.gsub("&", "&amp;").gsub('"', "&quot;").gsub("<", "&lt;").gsub(">", "&gt;")
      end
    end

    # what strip_tags uses: no tags, and no script or style text either
    class FullSanitizer < Sanitizer
      def sanitize(html, options = {})
        return nil if html.nil?
        super(html.to_s.gsub(%r{<(script|style)\b[^>]*>.*?</\1\s*>}mi, ""), options)
      end
    end

    class LinkSanitizer < Sanitizer
      private

      # every tag but <a> stays as written, comments too
      def tag_for(m)
        m[2] && m[2].downcase == "a" ? "" : m[0]
      end

      def keep_other?
        true
      end
    end

    class SafeListSanitizer < Sanitizer
      class << self
        attr_accessor :allowed_tags, :allowed_attributes
      end
      self.allowed_tags = Set.new(%w[strong em b i p code pre tt samp kbd var sub sup dfn cite big small
                                     address hr br div span h1 h2 h3 h4 h5 h6 ul ol li dl dt dd abbr
                                     acronym a img blockquote del ins time])
      self.allowed_attributes = Set.new(%w[href src width height alt cite datetime title class name xml:lang abbr])

      def sanitize(html, options = {})
        @tags = options[:tags] ? Set.new(options[:tags]) : self.class.allowed_tags
        @attributes = options[:attributes] ? Set.new(options[:attributes]) : self.class.allowed_attributes
        super
      end

      def sanitize_css(style)
        ""
      end

      private

      def tag_for(m)
        name = m[2].downcase
        return "" unless @tags.include?(name)
        return "</#{name}>" unless m[1].empty?
        attrs = +""
        m[3].scan(ATTR) do
          a = Regexp.last_match
          key = a[1].downcase
          next unless @attributes.include?(key)
          value = a[2] || a[3] || a[4] || ""
          next if URI_ATTRS.include?(key) && !SAFE_URI.match?(value.strip)
          attrs << %( #{key}="#{escape_attr(value)}")
        end
        "<#{name}#{attrs}>"
      end
    end

    class PermitScrubber; end
    class TargetScrubber < PermitScrubber; end
    class TextOnlyScrubber; end
  end
  Html = HTML

  module HTML4
    class Sanitizer
      def self.full_sanitizer
        HTML::FullSanitizer
      end

      def self.link_sanitizer
        HTML::LinkSanitizer
      end

      def self.safe_list_sanitizer
        HTML::SafeListSanitizer
      end
    end
  end

  module HTML5
    Sanitizer = HTML4::Sanitizer
  end
end
