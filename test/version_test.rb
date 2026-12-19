require_relative "test_helper"
require "picoruby_on_rails/version"

class VersionTest < Minitest::Test
  def spec
    @spec ||= Gem::Specification.load(File.join(POR_ROOT, "picoruby-on-rails.gemspec"))
  end

  def test_version_is_a_release_number
    assert_match(/\A\d+\.\d+\.\d+\z/, PicoRubyOnRails::VERSION)
  end

  def test_gemspec_names_and_executable
    assert_equal "picoruby-on-rails", spec.name
    assert_equal PicoRubyOnRails::VERSION, spec.version.to_s
    assert_equal ["prails"], spec.executables
    assert_equal "exe", spec.bindir
    assert spec.required_ruby_version.satisfied_by?(Gem::Version.new("3.2.0"))
  end

  def test_gemspec_dependencies
    railties = spec.runtime_dependencies.find { |d| d.name == "railties" }
    refute_nil railties
    assert_equal ">= 8.2.0.alpha", railties.requirement.to_s
    assert spec.runtime_dependencies.any? { |d| d.name == "webrick" }
  end

  def test_gemspec_files
    files = spec.files
    %w[lib/picoruby_on_rails.rb libexec/picoruby exe/prails lib/picoruby_on_rails/exe/bundle].each do |f|
      assert_includes files, f
    end
    assert_empty files.grep(%r{\A(bin/|examples/|notes/|build)})
  end
end
