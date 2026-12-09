class Module
  # A visibility helper PicoRuby lacks. A no-op. Candidate for PicoRuby
  # itself.
  def ruby2_keywords(*); end unless method_defined?(:ruby2_keywords)
end
