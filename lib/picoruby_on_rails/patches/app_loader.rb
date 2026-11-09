# Rails::AppLoader after `require "rails/app_loader"`: inside an app, the
# rails command execs Gem.ruby on the app's bin/rails, which would start a
# fresh interpreter without the shims or the load path bin/por sets up.
# The app's bin/rails runs in this process instead, from the app's root,
# where exec_app has already moved.
module Rails
  module AppLoader
    private

    def exec(_ruby, exe, *argv)
      $0 = exe
      ARGV.replace(argv)
      load File.expand_path(exe)
      exit
    end
  end
end
