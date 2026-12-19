require_relative "test_helper"
require "open3"

# The stand-ins under lib/ (puma.rb, psych.rb, ...) are for PicoRuby. On
# CRuby, where the gem's lib/ is on the load path of every app that bundles
# it, each one hands over to the real file. Run in a child CRuby so the
# requires are fresh.
class PassThroughTest < Minitest::Test
  def cruby(code)
    out, err, status = Open3.capture3("ruby", "-I", File.join(POR_ROOT, "lib"), "-e", code)
    [out, err, status]
  end

  def test_puma_on_cruby_is_the_real_puma
    out, err, status = cruby('require "puma"; print Puma::Const::PUMA_VERSION')
    assert status.success?, err
    assert_equal Gem.loaded_specs["puma"].version.to_s, out
    refute_equal "0.0.0-por", out
  end

  def test_psych_on_cruby_is_the_real_psych
    out, err, status = cruby('require "psych"; print Psych.respond_to?(:safe_load)')
    assert status.success?, err
    assert_equal "true", out
  end

  # No gem has a rackup/handler/puma.rb on CRuby: Rackup::Handler.get(:puma)
  # tries that name, rescues the LoadError (ours, with the gem's lib first)
  # and takes puma's rack/handler/puma.rb, as it does without this gem.
  def test_rackup_puma_handler_on_cruby_is_pumas
    skip "rackup is not in the bundle" unless Gem.loaded_specs["rackup"]
    out, err, status = cruby('require "rackup"; h = Rackup::Handler.get(:puma); require "puma"; print h.name, " ", Puma::Const::PUMA_VERSION')
    assert status.success?, err
    assert_equal "Rackup::Handler::Puma #{Gem.loaded_specs["puma"].version}", out
  end

  def test_picoruby_on_rails_on_cruby_defines_nothing
    out, err, status = cruby('require "picoruby_on_rails"; print defined?(PicoRubyOnRails::PATCHES).inspect')
    assert status.success?, err
    assert_equal "nil", out
  end

  def test_pass_through_without_a_real_file_raises
    require "picoruby_on_rails/pass_through"
    e = assert_raises(LoadError) do
      PicoRubyOnRails.pass_through(File.join(POR_ROOT, "lib/no_such_por_stand_in.rb"))
    end
    assert_equal "cannot load such file -- no_such_por_stand_in (picoruby-on-rails has only its PicoRuby stand-in)", e.message
  end
end
