require_relative "test_helper"
require "picoruby_rails/launcher"
require "tmpdir"
require "open3"
require "rbconfig"

class LauncherTest < Minitest::Test
  Launcher = PicoRubyRails::Launcher

  # Launcher.checkout_picoruby replaced for the block (the checkout's own
  # build would win the search otherwise)
  def with_checkout_picoruby(value)
    singleton = Launcher.singleton_class
    original = Launcher.method(:checkout_picoruby)
    redefine = ->(body) { verbose, $VERBOSE = $VERBOSE, nil; singleton.send(:define_method, :checkout_picoruby, body); $VERBOSE = verbose }
    redefine.call(-> { value })
    yield
  ensure
    redefine.call(original)
  end

  def test_find_picoruby_prefers_the_env
    assert_equal PICORUBY, Launcher.find_picoruby({ "PICORUBY" => PICORUBY, "PATH" => "" })
  end

  def test_find_picoruby_rejects_a_non_executable_env
    Dir.mktmpdir do |dir|
      file = File.join(dir, "picoruby")
      File.write(file, "")
      e = assert_raises(Launcher::Error) { Launcher.find_picoruby({ "PICORUBY" => file, "PATH" => "" }) }
      assert_equal "PICORUBY=#{file} is not an executable file", e.message
      e = assert_raises(Launcher::Error) { Launcher.find_picoruby({ "PICORUBY" => dir, "PATH" => "" }) }
      assert_equal "PICORUBY=#{dir} is not an executable file", e.message
    end
  end

  def test_find_picoruby_skips_its_own_libexec
    Dir.mktmpdir do |dir|
      file = File.join(dir, "picoruby")
      File.write(file, "#!/bin/sh\n")
      File.chmod(0o755, file)
      with_checkout_picoruby(nil) do
        assert_equal file, Launcher.find_picoruby({ "PATH" => "#{Launcher::LIBEXEC}:#{dir}" })
      end
    end
  end

  # libexec/picoruby of this checkout is the launcher itself: a PATH with
  # libexec/ on it, or PICORUBY naming it, must not loop
  def test_find_picoruby_skips_the_gems_own_libexec
    Dir.mktmpdir do |dir|
      file = File.join(dir, "picoruby")
      File.write(file, "#!/bin/sh\n")
      File.chmod(0o755, file)
      with_checkout_picoruby(nil) do
        assert_equal file, Launcher.find_picoruby({ "PATH" => "#{Launcher::GEM_ROOT}/libexec:#{dir}" })
      end
      own = File.join(Launcher::GEM_ROOT, "libexec/picoruby")
      e = assert_raises(Launcher::Error) { Launcher.find_picoruby({ "PICORUBY" => own, "PATH" => "" }) }
      assert_equal "PICORUBY=#{own} is this launcher, not PicoRuby", e.message
    end
  end

  def test_find_picoruby_nil_when_none
    Dir.mktmpdir do |dir|
      with_checkout_picoruby(nil) do
        assert_nil Launcher.find_picoruby({ "PATH" => dir })
      end
    end
  end

  def test_bootstrap_order_and_quoting
    src = Launcher.bootstrap(lock: "/tmp/a b/Gemfile.lock", picoruby: "/opt/p", target: "/tmp/a b/x.rb")
    assert_operator src.index("stop_unless_adequate"), :<, src.index("Gem.setup")
    assert_includes src, 'stop_unless_adequate("/opt/p")'
    assert_includes src, 'Gem.setup("/tmp/a b/Gemfile.lock")'
    assert_includes src, 'load "/tmp/a b/x.rb"'
    assert_includes src, '$0 = "/tmp/a b/x.rb"'
    unshift = "$LOAD_PATH.unshift #{Launcher::LIB.inspect}"
    first = src.index(unshift)
    second = src.index(unshift, first + 1)
    refute_nil second
    assert_operator src.index("Gem.setup"), :<, second
    assert_includes src, RbConfig::CONFIG["rubylibdir"].inspect
    assert_includes src, 'require "picoruby_rails"'

    src = Launcher.bootstrap(lock: "/l", picoruby: "/p", code: "puts 1\nputs 2")
    assert_includes src, "$0 = \"-e\"\nputs 1\nputs 2\n"
    refute_includes src, "load "
  end

  def test_bootstrap_needs_a_target_or_code
    assert_raises(ArgumentError) { Launcher.bootstrap(lock: "/l", picoruby: "/p") }
  end

  def test_child_env
    env = Launcher.child_env("/opt/p", "/app/Gemfile", { "PATH" => "/usr/bin" })
    assert_equal "#{Launcher::LIBEXEC}:#{RbConfig::CONFIG["bindir"]}:/usr/bin", env["PATH"]
    assert_equal "/opt/p", env["PICORUBY"]
    assert_equal "/app/Gemfile", env["BUNDLE_GEMFILE"]
    assert_equal Gem.path.join(":"), env["GEM_PATH"]
    assert_equal "1048576", env["PICORUBY_HEAP_SIZE"]
    assert_equal "99", Launcher.child_env("/p", "/g", { "PATH" => "", "PICORUBY_HEAP_SIZE" => "99" })["PICORUBY_HEAP_SIZE"]
  end

  # setup_bundle in a child CRuby, from a directory of its own, without the
  # test's own bundle in the environment
  def setup_bundle_in(dir, before: "")
    code = "#{before}; require \"picoruby_rails/launcher\"; PicoRubyRails::Launcher.main([]) { PicoRubyRails::Launcher.setup_bundle; puts \"ok\" }"
    Bundler.with_unbundled_env do
      Open3.capture3("ruby", "-I", File.join(PICORUBY_RAILS_ROOT, "lib"), "-e", code, chdir: dir)
    end
  end

  def lock_rake_only(dir)
    File.write(File.join(dir, "Gemfile"), "source \"https://rubygems.org\"\ngem \"rake\"\n")
    Bundler.with_unbundled_env do
      _o, e, s = Open3.capture3("bundle", "lock", "--local", chdir: dir)
      assert s.success?, e
    end
  end

  # RubyGems' wrapper for an installed `prails` activates the gem before
  # Bundler runs, and bundler/setup leaves activated specs in
  # Gem.loaded_specs: membership is the lock's to say
  def test_setup_bundle_rejects_a_pre_activated_gem_the_lock_lacks
    Dir.mktmpdir do |dir|
      lock_rake_only(dir)
      gemspec = File.join(PICORUBY_RAILS_ROOT, "picoruby-rails.gemspec")
      before = "Gem.loaded_specs[\"picoruby-rails\"] = Gem::Specification.load(#{gemspec.inspect})"
      _out, err, status = setup_bundle_in(dir, before: before)
      assert_equal 1, status.exitstatus
      assert_includes err, "picoruby-rails is not in"
    end
  end

  def test_setup_bundle_without_a_gemfile
    Dir.mktmpdir do |dir|
      _out, err, status = setup_bundle_in(dir)
      assert_equal 1, status.exitstatus
      assert err.start_with?("prails: no Gemfile found"), err
    end
  end

  def test_setup_bundle_without_a_lock
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "Gemfile"), "source \"https://rubygems.org\"\ngem \"rake\"\n")
      _out, err, status = setup_bundle_in(dir)
      assert_equal 1, status.exitstatus
      assert_includes err, "run `bundle install`"
    end
  end

  def test_setup_bundle_without_the_gem
    Dir.mktmpdir do |dir|
      lock_rake_only(dir)
      _out, err, status = setup_bundle_in(dir)
      assert_equal 1, status.exitstatus
      assert_includes err, "picoruby-rails is not in"
    end
  end
end
