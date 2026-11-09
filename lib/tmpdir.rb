# tmpdir. CRuby's own tmpdir.rb (Dir.tmpdir, Dir.mktmpdir, Dir::Tmpname,
# which Tempfile builds on) runs where the build has File::Stat
# (mruby-file-stat, see build_config.rb): it is the next tmpdir.rb on the
# load path. Without File::Stat, the Dir.tmpdir and Dir.mktmpdir below.
if File.const_defined?(:Stat)
  dirs = $LOAD_PATH
  i = 0
  n = dirs.size
  found = nil
  while i < n && found.nil?
    path = File.join(dirs[i], "tmpdir.rb")
    found = path if path != File.expand_path(__FILE__) && File.file?(path)
    i += 1
  end
  raise LoadError, "cannot load such file -- tmpdir" unless found
  load found
else
  class Dir
    def self.tmpdir
      ENV["TMPDIR"] || "/tmp"
    end

    def self.mktmpdir(prefix = "d", base = nil)
      require "securerandom"
      path = File.join(base || tmpdir, "#{prefix.is_a?(Array) ? prefix[0] : prefix}#{SecureRandom.hex(4)}")
      Dir.mkdir(path)
      return path unless block_given?
      begin
        yield path
      ensure
        # best effort; PicoRuby has no FileUtils.rm_rf
        Dir.rmdir(path) rescue nil
      end
    end
  end
end
