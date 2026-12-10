# The PicoRuby that picoruby-on-rails runs on: PicoRuby's host build with
# the standard mruby gems (build_config/host-full.rb) plus the gems Rails
# needs from it, built here,
# not in the PicoRuby checkout. bin/build-picoruby runs it:
#   MRUBY_CONFIG=path/to/this/file rake -j8   (in the PicoRuby checkout)
ENV["MRUBY_BUILD_DIR"] ||= "#{__dir__}/build"
ENV["INSTALL_DIR"] ||= "#{__dir__}/build/bin"
load "#{MRUBY_ROOT}/build_config/host-full.rb"

MRuby::Build.new do |conf|
  # StringIO, in C: CRuby's is a C extension
  conf.gem github: "ksss/mruby-stringio"

  # IO.copy_stream: WEBrick sends a file body with it
  conf.gem gemdir: "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems/mruby-io-copy-stream"

  # File.stat, File.lstat and File::Stat: FileUtils needs them (chmod_R,
  # cp, rm_rf), and mruby-io leaves them out
  conf.gem(ENV["MRUBY_FILE_STAT"] || File.expand_path("../../ksss/mruby-file-stat", __dir__)) do
    # it asks for mruby-time for Time.at; picoruby-time has that and
    # conflicts with mruby-time. This runs after the gem's own spec.
    dependencies.reject! { |d| d[:gem] == "mruby-time" }
  end
end
