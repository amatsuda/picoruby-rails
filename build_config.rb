# The PicoRuby that picoruby-on-rails runs on: PicoRuby's host build with
# the standard mruby gems (build_config/host-full.rb) plus the gems Rails
# needs from it, built here,
# not in the PicoRuby checkout. bin/build-picoruby runs it:
#   MRUBY_CONFIG=path/to/this/file rake -j8   (in the PicoRuby checkout)
ENV["MRUBY_BUILD_DIR"] ||= "#{__dir__}/build"
ENV["INSTALL_DIR"] ||= "#{__dir__}/build/bin"
load "#{MRUBY_ROOT}/build_config/host-full.rb"

MRuby::Build.new do |conf|
  # StringIO, in C: CRuby's is a C extension (mruby's own since
  # mruby/mruby#8053, imported from ksss/mruby-stringio)
  conf.gem gemdir: "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems/mruby-stringio"

  # File.stat, File.lstat and File::Stat: FileUtils needs them (chmod_R,
  # cp, rm_rf), and mruby-io leaves them out (mruby's mruby-io-stat, opt-in).
  # It declares mruby-time for Time.at, which picoruby-time's Time answers;
  # PicoRuby has no mruby-time, so that dependency is dropped.
  conf.gem gemdir: "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems/mruby-io-stat" do |spec|
    spec.dependencies.delete_if { |d| d[:gem] == "mruby-time" }
  end
end
