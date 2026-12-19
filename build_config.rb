# The PicoRuby that picoruby-on-rails runs on: PicoRuby's host build
# (build_config/default.rb, which has every gem Rails needs from it),
# built here, not in the PicoRuby checkout. bin/build-picoruby runs it:
#   MRUBY_CONFIG=path/to/this/file rake -j8   (in the PicoRuby checkout)
ENV["MRUBY_BUILD_DIR"] ||= "#{__dir__}/build"
ENV["INSTALL_DIR"] ||= "#{__dir__}/build/bin"
load "#{MRUBY_ROOT}/build_config/default.rb"
