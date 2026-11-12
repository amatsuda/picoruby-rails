# File.birthtime, over File::Stat from mruby-file-stat (build_config.rb
# builds it in). The rest of CRuby's FileTest is mruby-io's and
# mruby-io-ftype's since mruby/mruby#7817.
unless File.respond_to?(:birthtime)
  def File.birthtime(path)
    File.stat(path).birthtime
  end
end
