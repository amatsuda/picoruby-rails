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
      Install PicoRuby's host build from master after 2026-12-19, or the next release:
        brew install --HEAD picoruby
    MSG
    assert_equal expected, err
  end

  def test_features_list
    labels = Check::FEATURES.map(&:first)
    assert_equal 11, labels.size
    assert_equal "rubygems (picoruby-rubygems, Gem.setup)", labels.first
    assert_includes labels, "File::Stat (mruby-io-stat)"
  end
end
