class Module
  # A visibility helper PicoRuby lacks. A no-op. Candidate for PicoRuby
  # itself.
  def ruby2_keywords(*); end unless method_defined?(:ruby2_keywords)

  # Where a constant was defined, as CRuby answers: [path, line] when
  # known, [] when not (CRuby: a constant defined in C), nil for a constant
  # that does not exist. mruby records no constant locations, so a defined
  # constant always answers []. Zeitwerk reads it for a log line. In
  # mruby-metaprog since mruby/mruby#7914 (2026-12-04), a day after
  # PicoRuby's mruby pin; this goes once the pin moves past it.
  unless method_defined?(:const_source_location)
    def const_source_location(name, inherit = true)
      const_defined?(name, inherit) ? [] : nil
    end
  end
end
