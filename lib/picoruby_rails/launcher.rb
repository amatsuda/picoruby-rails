# CRuby only: what exe/prails and libexec/picoruby do before PicoRuby
# runs. The app's bundle is set up with Bundler (its Gemfile rule: BUNDLE_GEMFILE,
# else the nearest Gemfile above the current directory), a PicoRuby is found,
# a bootstrap file is written, and PicoRuby is exec'd on it. The bootstrap
# checks the PicoRuby (picoruby_rails/check), puts the lock's gems on the
# load path with picoruby-rubygems' Gem.setup, this gem's lib/ first, CRuby's
# pure-Ruby stdlib last, loads the shims, then the target.
require "rbconfig"
require "tmpdir"
require_relative "check"

module PicoRubyRails
  module Launcher
    class Error < StandardError; end

    GEM_ROOT = File.expand_path("../..", __dir__)
    LIB = File.join(GEM_ROOT, "lib")
    LIBEXEC = File.join(GEM_ROOT, "libexec")

    INSTALL_HELP = <<~MSG
      prails: no picoruby on PATH (set PICORUBY=/path/to/picoruby to name one).
      Rails needs PicoRuby's host build from master after 2026-12-19, or the next release:
        brew install --HEAD picoruby
      or, from a checkout of picoruby/picoruby: MRUBY_CONFIG=build_config/default.rb rake
    MSG

    module_function

    # Runs the block; an Error is printed as `prails: ...` and exits 1.
    def main(_argv)
      yield
    rescue Error => e
      warn "prails: #{e.message}"
      exit 1
    end

    # $PICORUBY, else the checkout's own build (bin/build-picoruby), else the
    # first `picoruby` on PATH. This gem's libexec/ is on the PATH of every
    # process prails starts, so it is skipped: its picoruby is this launcher.
    def find_picoruby(env = ENV)
      named = env["PICORUBY"]
      if named && !named.empty?
        raise Error, "PICORUBY=#{named} is not an executable file" unless File.file?(named) && File.executable?(named)
        raise Error, "PICORUBY=#{named} is this launcher, not PicoRuby" if launcher?(named)
        return named
      end
      checkout = checkout_picoruby
      return checkout if checkout
      (env["PATH"] || "").split(File::PATH_SEPARATOR).each do |dir|
        next if dir.empty?
        candidate = File.join(dir, "picoruby")
        next if launcher?(candidate)
        return candidate if File.file?(candidate) && File.executable?(candidate)
      end
      nil
    end

    # libexec/picoruby: this launcher again, which would exec itself forever
    def launcher?(path)
      File.expand_path(path).start_with?("#{LIBEXEC}/")
    end

    # build/bin/picoruby when this is the checkout, not an installed gem.
    # PICORUBY_RAILS_NO_CHECKOUT_PICORUBY hides it, for the tests of the PATH search.
    def checkout_picoruby
      return nil if ENV["PICORUBY_RAILS_NO_CHECKOUT_PICORUBY"]
      path = File.join(GEM_ROOT, "build/bin/picoruby")
      File.executable?(path) ? path : nil
    end

    # The app's Gemfile and lock, with the bundle set up in this process.
    def setup_bundle
      require "bundler"
      begin
        gemfile = Bundler.default_gemfile.to_s
      rescue Bundler::GemfileNotFound
        raise Error, "no Gemfile found: prails runs inside a Rails app whose Gemfile has picoruby-rails"
      end
      lock = Bundler.default_lockfile.to_s
      raise Error, "no #{lock}; run `bundle install` on CRuby first" unless File.file?(lock)
      # the lock's word, not Gem.loaded_specs: RubyGems' wrapper for an
      # installed prails activates this gem before Bundler runs
      unless Bundler.locked_gems.specs.any? { |s| s.name == "picoruby-rails" }
        raise Error, "picoruby-rails is not in #{gemfile}; add gem \"picoruby-rails\" and run `bundle install`"
      end
      require "bundler/setup"
      [gemfile, lock]
    end

    # The Ruby PicoRuby runs: a file (`load`) or a `require` target.
    # The program is the file at `target`, as `picoruby FILE`, or the text of
    # `code`, as `picoruby -e CODE`: exactly one of the two.
    def bootstrap(lock:, picoruby:, target: nil, code: nil)
      raise ArgumentError, "one of target: or code:" if target.nil? == code.nil?
      lib = LIB.inspect
      src = +""
      src << "$LOAD_PATH.unshift #{lib}\n"
      src << "require \"picoruby_rails/check\"\n"
      src << "PicoRubyRails::Check.stop_unless_adequate(#{picoruby.inspect})\n"
      src << "require \"rubygems\"\n"
      src << "begin\n"
      src << "  Gem.setup(#{lock.inspect})\n"
      src << "rescue Gem::MissingSpecError => e\n"
      src << "  $stderr.puts \"prails: \#{e.message}; run `bundle install` on CRuby\"\n"
      src << "  exit 1\n"
      src << "end\n"
      # Gem.setup prepends the bundle's paths; this gem's stand-ins come first
      src << "$LOAD_PATH.unshift #{lib}\n"
      rubylibdir = RbConfig::CONFIG["rubylibdir"].inspect
      src << "$LOAD_PATH << #{rubylibdir} unless $LOAD_PATH.include?(#{rubylibdir})\n"
      src << "require \"picoruby_rails\"\n"
      if code
        src << "$0 = \"-e\"\n"
        src << code << "\n"
      else
        src << "$0 = #{target.inspect}\n"
        src << "load #{target.inspect}\n"
      end
      src
    end

    # The environment PicoRuby runs with. PATH: this gem's libexec/ first, so
    # `picoruby` (a binstub's shebang, Gem.ruby's basename) is the launcher
    # again; CRuby's bindir next, so `ruby` and `bundle` are the CRuby that
    # ran prails.
    def child_env(picoruby, gemfile, env = ENV)
      {
        "PICORUBY" => picoruby,
        "GEM_PATH" => Gem.path.join(File::PATH_SEPARATOR),
        "BUNDLE_GEMFILE" => gemfile,
        "PICORUBY_HEAP_SIZE" => env["PICORUBY_HEAP_SIZE"] || "1048576",
        "PATH" => [LIBEXEC, RbConfig::CONFIG["bindir"], env["PATH"]].join(File::PATH_SEPARATOR),
      }
    end

    # `prails ARGS`: the bundle's rails command, on PicoRuby. Inside an app
    # Rails itself then execs `Gem.ruby bin/rails`, libexec/picoruby here.
    def rails(args)
      setup_bundle
      run(args, target: Gem.bin_path("railties", "rails"))
    end

    # `prails doctor`: the PicoRuby found, its version line, the Gemfile in
    # force, and one line per feature Rails needs (picoruby_rails/check).
    # Returns the exit status: 1 when something is missing or wrong.
    def doctor(out = $stdout, env = ENV)
      gemfile, = setup_bundle
      picoruby = find_picoruby(env)
      unless picoruby
        $stderr.print INSTALL_HELP
        return 1
      end
      out.puts "picoruby:  #{picoruby}"
      version, status = version_line(picoruby)
      out.puts "           #{version}"
      railties = Gem.loaded_specs["railties"]
      out.puts "Gemfile:   #{gemfile} (railties #{railties ? railties.version : "not in the lock"})"
      return 1 unless status
      probe = "$LOAD_PATH.unshift #{LIB.inspect}; require \"picoruby_rails/check\"; PicoRubyRails::Check.print_report"
      report = IO.popen([child_env(picoruby, gemfile, env), picoruby, "-e", probe], &:read).to_s
      lines = report.lines
      # the report, and nothing else: a binary that answers --version but is
      # not PicoRuby (a shell, CRuby) prints something else or nothing
      unless $?.success? && lines.size == Check::FEATURES.size && lines.all? { |l| l.end_with?("ok\n", "missing\n") }
        out.print report
        out.puts "           did not run the probe (exit #{$?.exitstatus})"
        return 1
      end
      out.print report
      lines.any? { |l| l.end_with?("missing\n") } ? 1 : 0
    end

    # `picoruby --version`'s first line, and whether it answered
    def version_line(picoruby)
      line = IO.popen([picoruby, "--version"], err: [:child, :out], &:read).to_s.lines.first.to_s.chomp
      return [line, true] if $?.success? && !line.empty?
      ["did not answer --version (exit #{$?.exitstatus})", false]
    rescue SystemCallError => e
      ["did not answer --version (#{e.class})", false]
    end

    def run(args, target: nil, code: nil)
      gemfile, lock = setup_bundle
      picoruby = find_picoruby
      unless picoruby
        $stderr.print INSTALL_HELP
        exit 1
      end
      # under Dir.tmpdir and left to the OS: exec ends this process before
      # anything here could remove it
      path = File.join(Dir.tmpdir, "picoruby_rails-#{Process.pid}-#{rand(1 << 32)}.rb")
      File.write(path, bootstrap(lock: lock, picoruby: picoruby, target: target && File.expand_path(target), code: code))
      env = child_env(picoruby, gemfile)
      Bundler.with_original_env { exec(env, picoruby, path, *args) }
    end
  end
end
