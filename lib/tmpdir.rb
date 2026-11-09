# Dir.tmpdir / Dir.mktmpdir. Shim.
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
