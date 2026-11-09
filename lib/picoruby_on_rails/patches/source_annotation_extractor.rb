# rails notes finds the comments of a Ruby file with Prism, a C extension
# (lib/prism.rb is a stub). Its regexp goes over each line instead, as
# Rails did before Prism and still does for YAML; a "# TODO" inside a
# string counts then too. Not for upstream.
module PicoRubyOnRails
  module ParserExtractorByLine
    def annotations(file)
      Rails::SourceAnnotationExtractor::PatternExtractor.new(pattern).annotations(file)
    end
  end
end
Rails::SourceAnnotationExtractor::ParserExtractor.prepend(PicoRubyOnRails::ParserExtractorByLine)
