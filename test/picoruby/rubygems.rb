# rake test:picoruby, or libexec/picoruby test/picoruby/rubygems.rb (bundle exec ruby test/picoruby/rubygems.rb for CRuby).
# What Rails' generators ask RubyGems for when they shell out: the current
# Ruby (Gem.ruby) and a gem's executable (Gem.bin_path), and that the
# pair runs Bundler: `rails new` runs `"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" install`.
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

probe("Gem.ruby is an executable file", true) { File.executable?(Gem.ruby) }
probe("Gem.ruby is absolute", true) { Gem.ruby.start_with?("/") }
probe("Gem.ruby runs a Ruby file") do
  path = File.join(Dir.pwd, "tmp-rubygems-smoke-#{Process.pid}.rb")
  File.write(path, "print 1 + 1\n")
  begin
    `"#{Gem.ruby}" "#{path}"`
  ensure
    File.delete(path)
  end
end
probe("bin_path of bundler is a file", true) { File.file?(Gem.bin_path("bundler", "bundle")) }
probe("Gem.ruby runs bundler's executable", true) do
  out = `"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" --version`
  out.match?(/\A(Bundler version )?\d+\.\d+/)
end
probe("bundle exec rails runs Rails", true) do
  out = `"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" exec rails --version`
  out.start_with?("Rails ")
end
probe("bin_path of another gem's executable", "rake") { File.basename(Gem.bin_path("rake", "rake")) }
probe("bin_path of a gem that is not installed", Gem::GemNotFoundException) do
  begin
    Gem.bin_path("no_such_gem_picoruby_rails", "x")
  rescue Gem::GemNotFoundException => e
    e.class
  end
end
probe("the error is a Gem::Exception", true) { Gem::GemNotFoundException < Gem::Exception }
