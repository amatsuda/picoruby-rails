module Kernel
  # picoruby-require has require_relative and __dir__ (private, as in CRuby)
  # since picoruby/picoruby#593; these stand in for a build without them.
  unless method_defined?(:require_relative) || private_method_defined?(:require_relative)
    def require_relative(path)
      from = caller[0].to_s.split(":")[0]
      require File.expand_path(path, File.dirname(from))
    end
  end

  unless method_defined?(:__dir__) || private_method_defined?(:__dir__)
    def __dir__
      File.dirname(caller[0].to_s.split(":")[0])
    end
  end
end
