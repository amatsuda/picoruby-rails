require_relative "test_helper"
require "picoruby_rails/check"
require "open3"
require "stringio"

# check.rb runs on PicoRuby before anything else; here on CRuby with probe
# lists of its own, since CRuby has StringIO and friends too.
class CheckTest < Minitest::Test
  Check = PicoRubyRails::Check

  def test_missing_is_empty_for_features_cruby_has
    assert_equal [], Check.missing([["StringIO", "stringio"], ["File::Stat", :file_stat], ["Set", "set"]])
  end

  def test_missing_names_the_label_of_a_feature_that_fails_to_load
    assert_equal ["Nothing"], Check.missing([["Nothing", "no_such_picoruby_rails_feature"]])
  end

  def test_report_pairs_labels_with_status
    assert_equal [["Set", "ok"], ["Nothing", "missing"]],
      Check.report([["Set", "set"], ["Nothing", "no_such_picoruby_rails_feature"]])
  end

  def test_print_report_lines
    out = StringIO.new
    Check.print_report([["Set", "set"], ["Nothing", "no_such_picoruby_rails_feature"]], out)
    assert_equal "Set" + " " * 39 + "ok\n" + "Nothing" + " " * 35 + "missing\n", out.string
  end

  def test_stop_unless_adequate_returns_nil_when_adequate
    assert_nil Check.stop_unless_adequate("/x/picoruby", [["Set", "set"]])
  end

  def test_stop_unless_adequate_message
    code = 'require "picoruby_rails/check"; PicoRubyRails::Check.stop_unless_adequate("/x/picoruby", [["Nothing", "no_such_picoruby_rails_feature"], ["Nor this", "no_such_picoruby_rails_feature_2"]])'
    _out, err, status = Open3.capture3("ruby", "-I", File.join(PICORUBY_RAILS_ROOT, "lib"), "-e", code)
    assert_equal 1, status.exitstatus
    expected = <<~MSG
      prails: this PicoRuby lacks what Rails needs: Nothing, Nor this
        /x/picoruby: picoruby #{RUBY_ENGINE_VERSION}
      Install PicoRuby 4.1.0 or later, its host build (build_config/default.rb).
    MSG
    assert_equal expected, err
  end

  def test_version_ok_from_the_minimum_on
    assert Check.version_ok?("4.1.0")
    assert Check.version_ok?("4.1.1")
    assert Check.version_ok?("4.2.0")
    assert Check.version_ok?("4.10.0")
    assert Check.version_ok?("5.0.0")
  end

  def test_version_ok_refuses_older_releases
    refute Check.version_ok?("4.0.5")
    refute Check.version_ok?("4.0.6")
    refute Check.version_ok?("3.4.2")
  end

  def test_features_list
    labels = Check::FEATURES.map(&:first)
    assert_equal 12, labels.size
    assert_equal "PicoRuby 4.1.0 or later", labels.first
    assert_includes labels, "rubygems (picoruby-rubygems, Gem.setup)"
    assert_includes labels, "File::Stat (mruby-io-stat)"
  end
end
