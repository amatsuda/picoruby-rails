require_relative "test_helper"
require "open3"
require "tmpdir"

# exe/prails as a child process from the repo root, whose bundle has the gem
# (Gemfile: gemspec); the test's own Bundler environment is left behind.
class PrailsTest < Minitest::Test
  def prails(*args, env: {})
    Bundler.with_original_env do
      Open3.capture3(env, "ruby", File.join(PICORUBY_RAILS_ROOT, "exe/prails"), *args, chdir: PICORUBY_RAILS_ROOT)
    end
  end

  def test_doctor_ok_on_the_checkout_picoruby
    out, err, status = prails("doctor", env: { "PICORUBY" => PICORUBY })
    assert_equal 0, status.exitstatus, err
    assert_includes out, "picoruby:  #{PICORUBY}\n"
    assert_match(/^\s+picoruby \d+\.\d+\.\d+ \(/, out)
    assert_includes out, "Gemfile:   #{PICORUBY_RAILS_ROOT}/Gemfile (railties "
    assert_equal 11, out.lines.count { |l| l.end_with?("ok\n") }
    assert_equal 0, out.lines.count { |l| l.end_with?("missing\n") }
  end

  def test_doctor_with_a_binary_that_is_not_picoruby
    Dir.mktmpdir do |dir|
      fake = File.join(dir, "picoruby")
      File.write(fake, "#!/bin/sh\nexit 3\n")
      File.chmod(0o755, fake)
      out, _err, status = prails("doctor", env: { "PICORUBY" => fake })
      assert_equal 1, status.exitstatus
      assert_includes out, "did not answer --version (exit 3)"
    end
  end

  def fake_picoruby(dir, probe_script)
    fake = File.join(dir, "picoruby")
    File.write(fake, "#!/bin/sh\nif [ \"$1\" = --version ]; then echo 'picoruby 9.9.9 (fake)'; exit 0; fi\n#{probe_script}\n")
    File.chmod(0o755, fake)
    fake
  end

  # a binary that answers --version but is not PicoRuby (a shell, CRuby)
  # prints anything but the report: not a pass
  def test_doctor_with_a_binary_that_answers_version_but_runs_no_probe
    Dir.mktmpdir do |dir|
      fake = fake_picoruby(dir, "echo \"$@\"")
      out, _err, status = prails("doctor", env: { "PICORUBY" => fake })
      assert_equal 1, status.exitstatus
      assert_includes out, "did not run the probe"
    end
  end

  def test_doctor_exits_1_on_a_missing_feature
    require "picoruby_rails/check"
    n = PicoRubyRails::Check::FEATURES.size
    Dir.mktmpdir do |dir|
      lines = (["echo 'Zlib                                      missing'"] + ["echo 'Set                                       ok'"] * (n - 1)).join("\n")
      fake = fake_picoruby(dir, lines)
      out, _err, status = prails("doctor", env: { "PICORUBY" => fake })
      assert_equal 1, status.exitstatus
      refute_includes out, "did not run the probe"
      assert_includes out, "Zlib                                      missing\n"
    end
  end

  def test_doctor_without_picoruby
    Dir.mktmpdir do |dir|
      # PATH keeps CRuby's bindir so `ruby` and `bundle` still resolve
      path = "#{dir}:#{RbConfig::CONFIG["bindir"]}:/usr/bin:/bin"
      _out, err, status = prails("doctor", env: { "PICORUBY" => nil, "PATH" => path, "PICORUBY_RAILS_NO_CHECKOUT_PICORUBY" => "1" })
      assert_equal 1, status.exitstatus
      assert err.start_with?("prails: no picoruby on PATH"), err
    end
  end

  def picoruby(*args, env: {})
    Bundler.with_original_env do
      Open3.capture3(env, "ruby", File.join(PICORUBY_RAILS_ROOT, "libexec/picoruby"), *args, chdir: PICORUBY_RAILS_ROOT)
    end
  end

  # libexec/picoruby -e, like ruby -e: each -e is a line of the program
  def test_picoruby_e_runs_code_on_picoruby
    out, err, status = picoruby("-e", "puts RUBY_ENGINE", "-e", "p ARGV", "a", "b", env: { "PICORUBY" => PICORUBY })
    assert_equal 0, status.exitstatus, err
    assert_equal "mruby\n[\"a\", \"b\"]\n", out
  end

  def test_picoruby_without_a_file_or_code
    _out, err, status = picoruby(env: { "PICORUBY" => PICORUBY })
    assert_equal 1, status.exitstatus
    assert_equal "prails: usage: picoruby FILE [args] | picoruby -e CODE [-e CODE ...] [args]\n", err
  end

  def test_prails_runs_rails_version_on_picoruby
    out, err, status = prails("--version", env: { "PICORUBY" => PICORUBY })
    assert_equal 0, status.exitstatus, err
    assert out.start_with?("Rails 8.2.0"), out
  end
end
