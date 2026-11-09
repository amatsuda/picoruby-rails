# Minimal Etc. Shim.
module Etc
  def self.nprocessors; 1; end
  def self.getlogin; ENV["USER"]; end
end
