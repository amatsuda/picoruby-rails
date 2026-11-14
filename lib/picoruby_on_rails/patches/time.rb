# CRuby's time.rb (Time#httpdate, #rfc2822, #xmlschema, Time.httpdate,
# Time.rfc2822, Time.iso8601, Time.parse, ...), which Rack uses to serve
# files and set cookies. `require "time"` finds picoruby-time, built in, so
# the file never loads; and it does not compile as it is: its
# `# shareable_constant_value: literal` comment wraps each constant in a
# node the compiler does not implement. Here it is compiled without the
# comment, which only matters to Ractors. It requires date itself.
# Time.parse and Time.strptime still raise LocalJumpError in make_time,
# where `break` inside `begin ... end until true` has no loop to leave.
# Both are mruby compiler bugs.
unless Time.method_defined?(:httpdate)
  dirs = $LOAD_PATH
  path = nil
  i = dirs.size - 1
  # the last directory is CRuby's own library (bin/por)
  while i >= 0
    f = File.join(dirs[i], "time.rb")
    if File.exist?(f)
      path = f
      break
    end
    i -= 1
  end
  if path
    src = File.read(path).sub(/^# shareable_constant_value: \w+\n/, "")
    eval(src, TOPLEVEL_BINDING, path, 1)
  end
end
