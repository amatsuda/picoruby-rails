# rake test:picoruby, or libexec/picoruby test/picoruby/bundler.rb (PicoRuby only: it drives the mocked Bundler).
# Bundler.require over Gemfiles written here: a gem whose load stops at a
# native extension (puma) is passed over, as PicoRuby loads no C extension;
# a gem whose load stops at a missing Ruby file is still an error; a gem
# with no file of its name is passed over, as Bundler does.
require "bundler"
require "tmpdir"
NOTHING = Object.new
def probe(name, expected = NOTHING)
  r = yield
  if expected.equal?(NOTHING) || r == expected
    puts "ok   #{name}: #{r.inspect[0, 100]}"
  else
    puts "FAIL #{name}: got #{r.inspect[0, 200]}, expected #{expected.inspect[0, 200]}"
  end
rescue Exception => e
  puts "FAIL #{name}: #{e.class}: #{e.message[0, 200]}"
end

DIR = Dir.mktmpdir("picoruby_rails-bundler")
def with_gemfile(text)
  path = File.join(DIR, "Gemfile")
  File.write(path, text)
  ENV["BUNDLE_GEMFILE"] = path
  Bundler.instance_variable_set(:@dependencies, nil)
  yield
end

lib = File.join(DIR, "lib")
Dir.mkdir(lib)
Dir.mkdir(File.join(lib, "picoruby_rails_fake"))
File.write(File.join(lib, "picoruby_rails_fake.rb"), "require \"picoruby_rails_fake/no_such_file\"\n")
File.write(File.join(lib, "picoruby_rails_fake", "ext_only.rb"), "require \"picoruby_rails_fake/ext_only_ext\"\n")
File.write(File.join(lib, "picoruby_rails_fake", "ext_only_ext.bundle"), "")
File.write(File.join(lib, "picoruby_rails_fake", "ext_only_ext.so"), "")
$LOAD_PATH.unshift(lib)

probe("a gem whose load stops at its native extension is passed over", true) do
  with_gemfile("source 'https://rubygems.org'\ngem 'puma'\n") { Bundler.require; true }
end
probe("the extension-only gem here is passed over too", true) do
  with_gemfile("gem 'picoruby_rails_fake-ext_only', require: 'picoruby_rails_fake/ext_only'\n") { Bundler.require; true }
end
probe("a gem whose load stops at a missing Ruby file is an error", LoadError) do
  with_gemfile("gem 'picoruby_rails_fake'\n") do
    begin
      Bundler.require
      :no_error
    rescue LoadError => e
      e.message.end_with?("picoruby_rails_fake/no_such_file") ? LoadError : e.message
    end
  end
end
probe("a gem with no file of its name is passed over", true) do
  with_gemfile("gem 'picoruby_rails_fake-nothing-here'\n") { Bundler.require; true }
end
