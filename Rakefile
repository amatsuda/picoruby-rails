require 'bundler'
Bundler::GemHelper.install_tasks

require "rake/testtask"

# The CRuby-side tests (test/*_test.rb): the gem on CRuby, and the launcher
# before it execs PicoRuby.
Rake::TestTask.new(:test) do |t|
  t.libs << "test" << "lib"
  t.pattern = "test/*_test.rb"
end

namespace :test do
  # The PicoRuby-side tests (test/picoruby/*.rb): each file runs on PicoRuby
  # through libexec/picoruby, with the shims and the root Gemfile's bundle, and
  # prints one "ok"/"FAIL" line per probe.
  desc "Run test/picoruby/*.rb on PicoRuby through libexec/picoruby"
  task :picoruby do
    failed = Dir["test/picoruby/*.rb"].sort.reject do |file|
      puts "== #{file}"
      out = IO.popen(["libexec/picoruby", file], err: [:child, :out], &:read)
      puts out
      $?.success? && out.lines.none? { |l| l.start_with?("FAIL") }
    end
    abort "test:picoruby: FAIL in #{failed.join(", ")}" unless failed.empty?
  end
end

task default: %w[test test:picoruby]
