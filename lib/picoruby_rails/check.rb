# What Rails needs from a PicoRuby, checked before anything else runs on it.
# The bootstrap prails writes calls stop_unless_adequate first; `prails
# doctor` prints the report. PicoRuby 4.1.0 is the first release with all of
# it; the features are probed as well, since a build of another config can
# leave a gem out. Runs on any PicoRuby, and on CRuby for the tests.
module PicoRubyRails
  module Check
    # [label, probe]: a String is required (PicoRuby's built-in gems load
    # on require, a missing one raises LoadError); a Symbol names a method
    # here for what has no require name of its own.
    MINIMUM_VERSION = "4.1.0"

    FEATURES = [
      ["PicoRuby #{MINIMUM_VERSION} or later", :version_ok?],
      ["rubygems (picoruby-rubygems, Gem.setup)", "rubygems"],
      ["StringIO (mruby-stringio)", "stringio"],
      ["File::Stat (mruby-io-stat)", :file_stat],
      ["Socket (picoruby-socket)", "socket"],
      ["OpenSSL", "openssl"],
      ["Zlib", "zlib"],
      ["Pathname", "pathname"],
      ["Monitor", "monitor"],
      ["Thread", "thread"],
      ["YAML", "yaml"],
      ["Set", "set"],
    ]

    INSTALL = "Install PicoRuby #{MINIMUM_VERSION} or later, its host build (build_config/default.rb).\n"

    def self.ok?(probe)
      if probe.is_a?(Symbol)
        send(probe)
      else
        require probe
        return Gem.respond_to?(:setup) if "rubygems" == probe
        true
      end
    rescue LoadError, NotImplementedError, NameError
      false
    end

    # Compares major, minor and patch as numbers; a suffix such as "-dev"
    # on the patch is ignored.
    def self.version_ok?(v = version)
      have = v.to_s.split(".")
      want = MINIMUM_VERSION.split(".")
      i = 0
      while i < 3
        a = have[i].to_i
        b = want[i].to_i
        return b < a unless a == b
        i += 1
      end
      true
    end

    def self.file_stat
      File.stat("/")
      Object.const_defined?(:File) && File.const_defined?(:Stat)
    end

    def self.missing(features = FEATURES)
      labels = []
      i = 0
      n = features.size
      while i < n
        pair = features[i]
        labels << pair[0] unless ok?(pair[1])
        i += 1
      end
      labels
    end

    def self.report(features = FEATURES)
      rows = []
      i = 0
      n = features.size
      while i < n
        pair = features[i]
        rows << [pair[0], ok?(pair[1]) ? "ok" : "missing"]
        i += 1
      end
      rows
    end

    def self.print_report(features = FEATURES, out = $stdout)
      rows = report(features)
      i = 0
      n = rows.size
      while i < n
        row = rows[i]
        out.puts "#{row[0].ljust(42)}#{row[1]}"
        i += 1
      end
      nil
    end

    def self.version
      Object.const_defined?(:PICORUBY_VERSION) ? PICORUBY_VERSION : RUBY_ENGINE_VERSION
    end

    def self.stop_unless_adequate(picoruby_path, features = FEATURES)
      lacking = missing(features)
      return nil if lacking.empty?
      $stderr.puts "prails: this PicoRuby lacks what Rails needs: #{lacking.join(", ")}"
      $stderr.puts "  #{picoruby_path}: picoruby #{version}"
      $stderr.print INSTALL
      exit 1
    end
  end
end
