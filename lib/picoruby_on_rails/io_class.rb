# File.mtime, atime and ctime: mruby-io has them on an open File only.
# Rails' FileUpdateChecker asks File.mtime. Sent as mruby/mruby#7788.
class File
  [:mtime, :atime, :ctime].each do |m|
    next if respond_to?(m) || !method_defined?(m)
    define_singleton_method(m) { |path| File.open(path) { |f| f.__send__(m) } }
  end
end
