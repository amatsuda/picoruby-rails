# Kernel#system and Kernel#` for running a command on the host, over
# mruby-io's IO.popen and mruby-process: picoruby-shell's system runs
# PicoRuby shell commands instead. A list of words is quoted for the shell;
# in:, out: and err: take a path or an IO (out: an IO gets the command's
# output). system answers nil when the command could not run (exit 127), as
# CRuby does. Rails asks git for the revision so. Candidate for PicoRuby.
module Kernel
  def self.__por_shellword(w)
    w = w.to_s
    return "''" if w.empty?
    return w if w.match?(/\A[A-Za-z0-9_\-.,:\/@=+]+\z/)
    "'" + w.gsub("'", "'\\\\''") + "'"
  end

  def system(*args, **opts)
    env = args.first.is_a?(Hash) ? args.shift : {}
    cmd = args.size == 1 ? args[0].to_s : args.map { |a| Kernel.__por_shellword(a) }.join(" ")
    prefix = env.map { |k, v| "#{Kernel.__por_shellword(k)}=#{Kernel.__por_shellword(v)}" }.join(" ")
    cmd = "export #{prefix}; #{cmd}" unless prefix.empty?
    out_io = nil
    [[:in, "<"], [:out, ">"], [:err, "2>"]].each do |key, op|
      v = opts[key]
      next if v.nil?
      if v.is_a?(String)
        cmd << " #{op}#{Kernel.__por_shellword(v)}"
      elsif key == :out && v.respond_to?(:write)
        out_io = v
      end
    end
    io = IO.popen(cmd)
    output = io.read
    io.close
    if out_io
      out_io.write(output)
    elsif !output.empty?
      $stdout.write(output)
    end
    $?.exitstatus == 127 ? nil : $?.success?
  end

  def `(cmd)
    io = IO.popen(cmd.to_s)
    output = io.read
    io.close
    output
  end
end
