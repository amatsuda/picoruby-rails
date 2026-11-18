module Kernel
  # picoruby-require documents require_relative but the mruby build lacks it.
  unless method_defined?(:require_relative)
    def require_relative(path)
      from = caller[0].to_s.split(":")[0]
      require File.expand_path(path, File.dirname(from))
    end
  end

  unless method_defined?(:__dir__)
    def __dir__
      File.dirname(caller[0].to_s.split(":")[0])
    end
  end
end
