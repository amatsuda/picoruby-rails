# CRuby only. The stand-ins under lib/ (puma.rb, psych.rb, bundler.rb, ...)
# shadow a real library's file on PicoRuby, where the real one cannot load.
# An app that bundles this gem has lib/ on its load path on CRuby too, so
# each stand-in starts with
#
#   unless RUBY_ENGINE == "mruby"
#     require "picoruby_on_rails/pass_through"
#     PicoRubyOnRails.pass_through(__FILE__)
#     return
#   end
#
# and on CRuby the real file loads in its place: the next one of the same
# relative name on $LOAD_PATH after this gem's lib/, by `require` of its
# absolute path: __FILE__, __dir__ and require_relative are the real file's
# own, and a later require_relative back to it (puma's rack/handler/puma.rb,
# bundler/setup.rb) finds it loaded instead of running it again.
module PicoRubyOnRails
  LIB_DIR = File.expand_path("..", __dir__)

  def self.pass_through(file)
    relative = File.expand_path(file).delete_prefix("#{LIB_DIR}/")
    $LOAD_PATH.each do |dir|
      next if File.expand_path(dir) == LIB_DIR
      candidate = File.join(dir, relative)
      return require(candidate) if File.file?(candidate)
    end
    feature = relative.delete_suffix(".rb")
    raise LoadError, "cannot load such file -- #{feature} (picoruby-on-rails has only its PicoRuby stand-in)"
  end
end
