# What Rails needs from a PicoRuby, probed before anything else runs on it.
# The bootstrap prails writes calls stop_unless_adequate first; `prails
# doctor` prints the report. A version compare cannot do this job: PicoRuby's
# master has reported 4.0.6 since 2026-09-29, the day 4.0.5 shipped, and
# what is needed here (mruby-stringio, mruby-io-stat in the host build)
# landed on 2026-12-19. Runs on any PicoRuby, and on CRuby for the tests.
module PicoRubyOnRails
  module Check
    # [label, probe]: a String is required (PicoRuby's built-in gems load
    # on require, a missing one raises LoadError); a Symbol names a method
    # here for what has no require name of its own.
    FEATURES = [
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

    INSTALL = "Install PicoRuby's host build from master after 2026-12-19, or the next release:\n" \
              "  brew install --HEAD picoruby\n"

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
