# load_defaults 8.2 compiles ERB through Herb, a C extension PicoRuby
# cannot load. Erubi, Rails' engine before 8.2, takes its place right
# after load_defaults, so a generated app runs with its config as written
# and Herb is never referenced (its autoload would raise). Not for
# upstream: Herb would need a pure-Ruby parser.
module PicoRubyOnRails
  module LoadDefaultsWithoutHerb
    def load_defaults(target_version)
      super
      if respond_to?(:action_view) && action_view.erb_implementation == :herb
        action_view.erb_implementation = :erubi
      end
    end
  end
end
Rails::Application::Configuration.prepend(PicoRubyOnRails::LoadDefaultsWithoutHerb)
