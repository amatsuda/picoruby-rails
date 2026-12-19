require "rake/testtask"

# The CRuby-side tests (test/). The PicoRuby side is the smokes:
# bin/por bin/*-smoke.rb, and a generated app through bin/prails.
Rake::TestTask.new(:test) do |t|
  t.libs << "test" << "lib"
  t.pattern = "test/**/*_test.rb"
end

task default: :test
