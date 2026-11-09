# Minimal RbConfig. Shim: PicoRuby has no build-time configuration table.
module RbConfig
  CONFIG = {
    "host_os" => RUBY_PLATFORM,
    "ruby_version" => RUBY_VERSION,
    "ruby_install_name" => "picoruby",
    "RUBY_INSTALL_NAME" => "picoruby",
    "bindir" => "/usr/local/bin",
    "prefix" => "/usr/local",
    "exec_prefix" => "/usr/local",
    "libdir" => "/usr/local/lib",
    "rubylibdir" => "/usr/local/lib/picoruby",
    "sitelibdir" => "/usr/local/lib/picoruby/site_ruby",
    "datadir" => "/usr/local/share",
    "host_cpu" => "unknown",
    "DLEXT" => "so",
    "CC" => "cc",
    "EXEEXT" => "",
    "arch" => RUBY_PLATFORM,
    "MAJOR" => RUBY_VERSION.split(".")[0],
    "MINOR" => RUBY_VERSION.split(".")[1],
    "TEENY" => RUBY_VERSION.split(".")[2] || "0",
  }

  def self.ruby
    "picoruby"
  end
end
