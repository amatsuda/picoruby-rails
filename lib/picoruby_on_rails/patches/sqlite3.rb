# The sqlite3 gem's API on top of picoruby-sqlite3, after `require "sqlite3"`.
# Collected here while Active Record's SQLite3 adapter is brought up; the
# general parts are candidates for picoruby-sqlite3 itself.
class SQLite3
  # fork() does not exist here; Rails calls this at load
  module ForkSafety
    def self.suppress_warnings!; end
  end

  unless const_defined?(:Constants)
    module Constants
      module Open
        READONLY       = 0x00000001
        READWRITE      = 0x00000002
        CREATE         = 0x00000004
        DELETEONCLOSE  = 0x00000008
        EXCLUSIVE      = 0x00000010
        AUTOPROXY      = 0x00000020
        URI            = 0x00000040
        MEMORY         = 0x00000080
        NOMUTEX        = 0x00008000
        FULLMUTEX      = 0x00010000
        SHAREDCACHE    = 0x00020000
        PRIVATECACHE   = 0x00040000
        NOFOLLOW       = 0x01000000
      end
    end
  end

  class Database
    class << self
      def quote(string)
        string.gsub("'", "''")
      end

      alias __por_new new
      # new(filename, options = {}): the gem takes an options Hash
      def new(filename, options = nil, results_as_hash: false, &block)
        results_as_hash = options[:results_as_hash] || false if options.is_a?(Hash)
        __por_new(filename, results_as_hash: results_as_hash, &block)
      end
      alias open new
    end

    def encoding
      get_first_value("PRAGMA encoding")
    end

    def busy_timeout=(ms)
      execute("PRAGMA busy_timeout = #{ms.to_i}")
    end
    alias busy_handler_timeout= busy_timeout=

    # The gem runs every statement in sql and returns the rows of all of
    # them, each value as a String. Statements here are run by sqlite3_exec,
    # which picoruby-sqlite3 does not hand rows back from.
    def execute_batch2(sql)
      execute_batch(sql)
      []
    end
  end

  module Pragmas
    def mmap_size
      int_pragma("mmap_size")
    end

    def mmap_size=(size)
      pragma("mmap_size", size.to_i)
    end

    def journal_size_limit
      int_pragma("journal_size_limit")
    end

    def journal_size_limit=(size)
      pragma("journal_size_limit", size.to_i)
    end
  end

  class Statement
    alias __por_bind_params bind_params
    # the gem flattens: bind_params([1, 2]) binds 1 and 2
    def bind_params(*bind_vars)
      __por_bind_params(*bind_vars.flatten)
    end

    def each
      while true
        row = step
        break if done?
        yield row
      end
      self
    end

    def to_a
      rows = []
      each { |row| rows << row }
      rows
    end
  end
end
