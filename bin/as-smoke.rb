# Run with: bin/por bin/as-smoke.rb
# Probe Active Support piece by piece: require a file, then run one expression.
$probes = [
  ["active_support/core_ext/object/blank", -> { ["".blank?, [1].present?, nil.presence] }],
  ["active_support/core_ext/string/inflections", -> { ["person".pluralize, "HTMLParser".underscore, "foo_bar".camelize, "active_record".classify, "PostTag".tableize] }],
  ["active_support/core_ext/string/access", -> { ["hello".first(2) + "hello".last(2)] }],
  ["active_support/core_ext/string/filters", -> { ["  a  b ".squish, "hello world".truncate(8)] }],
  ["active_support/core_ext/string/indent", -> { ["a\nb".indent(2)] }],
  ["active_support/core_ext/string/output_safety", -> { ["<b>".html_safe.html_safe?, ERB::Util.html_escape("<a&b>")] }],
  ["active_support/core_ext/string/starts_ends_with", -> { ["abc".starts_with?("a")] }],
  ["active_support/core_ext/array/access", -> { [[1,2,3].second, [1,2,3].from(1)] }],
  ["active_support/core_ext/array/grouping", -> { [[1,2,3,4].in_groups_of(2), [1,2,3].split(2)] }],
  ["active_support/core_ext/array/conversions", -> { [[1,2,3].to_sentence, [1,2].to_fs(:db) { }] rescue [[1,2,3].to_sentence] }],
  ["active_support/core_ext/array/wrap", -> { [Array.wrap(nil), Array.wrap(1)] }],
  ["active_support/core_ext/array/extract_options", -> { [[1, {a: 1}].extract_options!] }],
  ["active_support/core_ext/hash/keys", -> { [{"a" => 1}.symbolize_keys, {a: 1}.stringify_keys, {a: {b: 1}}.deep_symbolize_keys] }],
  ["active_support/core_ext/hash/deep_merge", -> { [{a: {b: 1}}.deep_merge({a: {c: 2}})] }],
  ["active_support/core_ext/hash/except", -> { [{a: 1, b: 2}.except(:a)] }],
  ["active_support/core_ext/hash/slice", -> { [{a: 1, b: 2}.slice!(:a)] }],
  ["active_support/core_ext/hash/reverse_merge", -> { [{a: 1}.reverse_merge(a: 2, b: 3)] }],
  ["active_support/core_ext/hash/indifferent_access", -> { h = {a: 1}.with_indifferent_access; [h["a"], h[:a], h.class] }],
  ["active_support/core_ext/object/try", -> { [nil.try(:foo), "x".try(:upcase)] }],
  ["active_support/core_ext/object/deep_dup", -> { [{a: [1]}.deep_dup] }],
  ["active_support/core_ext/object/to_query", -> { [{a: 1, b: [2, 3]}.to_query] }],
  ["active_support/core_ext/object/json", -> { [{a: 1, "b" => [nil, true]}.to_json, "x".as_json] }],
  ["active_support/core_ext/object/with_options", -> { 1 }],
  ["active_support/core_ext/object/instance_variables", -> { [Object.new.instance_values] }],
  ["active_support/core_ext/module/delegation", -> { c = Class.new { attr_reader :x; delegate :size, to: :x; def initialize; @x = [1]; end }; [c.new.size] }],
  ["active_support/core_ext/module/attribute_accessors", -> { m = Module.new; m.mattr_accessor :foo; m.foo = 1; [m.foo] }],
  ["active_support/core_ext/class/attribute", -> { c = Class.new; c.class_attribute :x, default: 3; [c.x, Class.new(c).x] }],
  ["active_support/core_ext/module/introspection", -> { [ActiveSupport::Inflector.module_parent_name] }],
  ["active_support/core_ext/integer/inflections", -> { [1.ordinalize, 22.ordinal] }],
  ["active_support/core_ext/numeric/bytes", -> { [2.kilobytes, 1.5.megabytes] }],
  ["active_support/core_ext/numeric/conversions", -> { [1234567.to_fs(:delimited), 12.to_fs(:percentage)] }],
  ["active_support/core_ext/integer/time", -> { [1.day.class, (2.hours + 30.minutes).to_i] }],
  ["active_support/core_ext/enumerable", -> { [[1,2,3].sum, [[1,2]].index_by(&:first), [1,2,2].many?, [1,nil].compact_blank] }],
  ["active_support/core_ext/range/overlap", -> { [(1..3).overlap?(2..5)] }],
  ["active_support/core_ext/kernel/reporting", -> { silence_warnings { 1 } }],
  ["active_support/core_ext/symbol/starts_ends_with", -> { [:abc.starts_with?("a")] }],
  ["active_support/core_ext/securerandom", -> { [SecureRandom.base58(4).size] }],
  ["active_support/core_ext/digest/uuid", -> { [Digest::UUID.uuid_v5(Digest::UUID::DNS_NAMESPACE, "example.com")] }],
  ["active_support/inflector", -> { [ActiveSupport::Inflector.transliterate("héllo"), ActiveSupport::Inflector.parameterize("Hello World!")] }],
  ["active_support/concern", -> { m = Module.new { extend ActiveSupport::Concern; included { def self.hi; :hi; end } }; c = Class.new { include m }; [c.hi] }],
  ["active_support/callbacks", -> { c = Class.new { include ActiveSupport::Callbacks; define_callbacks :go; set_callback :go, :before, -> { @log = 1 }; def run; run_callbacks(:go) { @log += 1 }; @log; end }; [c.new.run] }],
  ["active_support/configurable", -> { c = Class.new { include ActiveSupport::Configurable; config_accessor :x }; c.x = 1; [c.x] }],
  ["active_support/ordered_options", -> { o = ActiveSupport::OrderedOptions.new; o.a = 1; [o.a, o.b] }],
  ["active_support/string_inquirer", -> { [ActiveSupport::StringInquirer.new("production").production?] }],
  ["active_support/notifications", -> { r = []; ActiveSupport::Notifications.subscribe("x") { |*a| r << a[0] }; ActiveSupport::Notifications.instrument("x") { }; r }],
  ["active_support/logger", -> { l = ActiveSupport::Logger.new(STDOUT); l.level = 1; [l.info("hi from AS logger")] }],
  ["active_support/cache", -> { c = ActiveSupport::Cache::MemoryStore.new; c.write("k", 1); [c.read("k"), c.fetch("j") { 2 }] }],
  ["active_support/message_verifier", -> { v = ActiveSupport::MessageVerifier.new("secret"); [v.verify(v.generate("hi"))] }],
  ["active_support/json", -> { [ActiveSupport::JSON.decode('{"a":[1,2]}'), ActiveSupport::JSON.encode({a: "b"})] }],
  ["active_support/core_ext/string/multibyte", -> { ["héllo".is_utf8?, "héllo".b.is_utf8?] }],
  ["active_support/duration", -> { [ActiveSupport::Duration.build(90).parts] }],
  ["active_support/number_helper", -> { [ActiveSupport::NumberHelper.number_to_currency(1234.5), ActiveSupport::NumberHelper.number_to_human_size(1234567)] }],
  ["active_support/i18n", -> { [I18n.t(:hello, default: "fallback")] }],
  ["active_support/time", -> { [1.day.ago.class] }],
  ["active_support/core_ext/date/calculations", -> { [Date.today.class] }],
  ["active_support/testing/time_helpers", -> { 1 }],
  ["active_support/dependencies/autoload", -> { 1 }],
  ["active_support/descendants_tracker", -> { 1 }],
  ["active_support/lazy_load_hooks", -> { r = []; ActiveSupport.on_load(:x) { r << self }; ActiveSupport.run_load_hooks(:x, 1); r }],
  ["active_support/parameter_filter", -> { [ActiveSupport::ParameterFilter.new([:password]).filter(password: "x", a: 1)] }],
  ["active_support/encrypted_file", -> { 1 }],
  ["active_support/execution_context", -> { 1 }],
  ["active_support/error_reporter", -> { [ActiveSupport::ErrorReporter.new.class] }],
]
require "active_support"
ok = 0
$probes.each do |(file, probe)|
  begin
    require file
  rescue Exception => e
    puts "LOAD #{file}: #{e.class}: #{e.message.to_s[0, 100]}  @ #{(e.backtrace || [])[0..1].map { |l| l.to_s.sub(/\A.*(rails|gems)\//, "") }.join(" <- ")}"
    next
  end
  begin
    r = probe.call
    ok += 1
    puts "ok   #{file}: #{r.inspect[0, 90]}"
  rescue Exception => e
    puts "RUN  #{file}: #{e.class}: #{e.message.to_s[0, 100]}  @ #{(e.backtrace || [])[0..1].map { |l| l.to_s.sub(/\A.*(rails|gems)\//, "") }.join(" <- ")}"
  end
end
puts "#{ok}/#{$probes.size} ok"
