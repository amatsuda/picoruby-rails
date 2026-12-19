require_relative "test_helper"
require "open3"
require "tmpdir"

# exe/prails as a child process from the repo root, whose bundle has the gem
# (Gemfile: gemspec); the test's own Bundler environment is left behind.
class PrailsTest < Minitest::Test
  def prails(*args, env: {})
    Bundler.with_original_env do
      Open3.capture3(env, "ruby", File.join(POR_ROOT, "exe/prails"), *args, chdir: POR_ROOT)
    end
  end

  def test_doctor_ok_on_the_checkout_picoruby
    out, err, status = prails("doctor", env: { "PICORUBY" => PICORUBY })
    assert_equal 0, status.exitstatus, err
    assert_includes out, "picoruby:  #{PICORUBY}\n"
    assert_match(/^\s+picoruby \d+\.\d+\.\d+ \(/, out)
    assert_includes out, "Gemfile:   #{POR_ROOT}/Gemfile (railties "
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

  def test_doctor_without_picoruby
    Dir.mktmpdir do |dir|
      # PATH keeps CRuby's bindir so `ruby` and `bundle` still resolve
      path = "#{dir}:#{RbConfig::CONFIG["bindir"]}:/usr/bin:/bin"
      _out, err, status = prails("doctor", env: { "PICORUBY" => nil, "PATH" => path, "POR_NO_CHECKOUT_PICORUBY" => "1" })
      assert_equal 1, status.exitstatus
      assert err.start_with?("prails: no picoruby on PATH"), err
    end
  end

  def test_prails_runs_rails_version_on_picoruby
    out, err, status = prails("--version", env: { "PICORUBY" => PICORUBY })
    assert_equal 0, status.exitstatus, err
    assert out.start_with?("Rails 8.2.0"), out
  end
end
