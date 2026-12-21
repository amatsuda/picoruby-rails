require_relative "test_helper"
require "picoruby_rails/version"

class VersionTest < Minitest::Test
  def spec
    @spec ||= Gem::Specification.load(File.join(PICORUBY_RAILS_ROOT, "picoruby-rails.gemspec"))
  end

  def test_version_is_a_release_number
    assert_match(/\A\d+\.\d+\.\d+\z/, PicoRubyRails::VERSION)
  end

  def test_gemspec_names_and_executable
    assert_equal "picoruby-rails", spec.name
    assert_equal PicoRubyRails::VERSION, spec.version.to_s
    assert_equal ["prails"], spec.executables
    assert_equal "exe", spec.bindir
    assert spec.required_ruby_version.satisfied_by?(Gem::Version.new("4.0.0"))
    refute spec.required_ruby_version.satisfied_by?(Gem::Version.new("3.4.0"))
  end

  def test_gemspec_dependencies
    railties = spec.runtime_dependencies.find { |d| d.name == "railties" }
    refute_nil railties
    assert_equal ">= 8.2.0.alpha", railties.requirement.to_s
    assert spec.runtime_dependencies.any? { |d| d.name == "webrick" }
  end

  # The stand-ins report a fake version. Rails compares some of them with
  # Gem::Version (Psych::VERSION in Active Record's YAML column coder), which
  # takes only letters, digits, dots and hyphens.
  def test_fake_versions_parse_as_gem_versions
    fakes = Dir[File.join(PICORUBY_RAILS_ROOT, "lib", "**", "*.rb")].flat_map { |f| File.read(f).scan(/"(0\.0\.0[^"]*)"/).flatten }
    refute_empty fakes
    fakes.uniq.each { |v| assert Gem::Version.correct?(v), "#{v.inspect} is not a Gem::Version" }
  end

  def test_gemspec_files
    files = spec.files
    %w[lib/picoruby_rails.rb libexec/picoruby exe/prails lib/picoruby_rails/exe/bundle].each do |f|
      assert_includes files, f
    end
    assert_empty files.grep(%r{\A(bin/|examples/|notes/|build)})
  end
end
