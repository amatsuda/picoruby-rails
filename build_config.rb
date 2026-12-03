# The PicoRuby that picoruby-on-rails runs on: PicoRuby's host build with
# the standard mruby gems (build_config/host-full.rb) plus the gems Rails
# needs from it, built here,
# not in the PicoRuby checkout. bin/build-picoruby runs it:
#   MRUBY_CONFIG=path/to/this/file rake -j8   (in the PicoRuby checkout)
ENV["MRUBY_BUILD_DIR"] ||= "#{__dir__}/build"
ENV["INSTALL_DIR"] ||= "#{__dir__}/build/bin"
load "#{MRUBY_ROOT}/build_config/host-full.rb"

MRuby::Build.new do |conf|
  # No cap of 131072 elements on an Array: mail's generated address parser
  # is a literal of 200,000. Proposed for host-full.rb itself; redundant
  # once PicoRuby's copy has it.
  conf.cc.defines << "MRB_ARY_LENGTH_MAX=0" unless conf.cc.defines.include?("MRB_ARY_LENGTH_MAX=0")

  # File.stat, File.lstat and File::Stat: FileUtils needs them (chmod_R,
  # cp, rm_rf), and mruby-io leaves them out
  conf.gem(ENV["MRUBY_FILE_STAT"] || File.expand_path("../../ksss/mruby-file-stat", __dir__)) do
    # it asks for mruby-time for Time.at; picoruby-time has that and
    # conflicts with mruby-time. This runs after the gem's own spec.
    dependencies.reject! { |d| d[:gem] == "mruby-time" }
  end
end
