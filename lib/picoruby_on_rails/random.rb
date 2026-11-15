# Random.urandom and Random::Formatter#random_number / #rand, which CRuby
# writes in C (random.c) and its random/formatter.rb builds on: SecureRandom
# needs both. Random itself is mruby-random. urandom reads picoruby-rng,
# which is /dev/urandom on a POSIX host. Upstream as mruby-random's
# Random::Formatter and the mruby-random-urandom gem; each part here
# stands down when the native one is there.
require "rng"

class Random
  unless respond_to?(:urandom)
    def self.urandom(n)
      # binary, as CRuby's: a String of n bytes is n characters
      RNG.random_string(n).b
    end
  end

  # mruby-random's own, once it has one, comes first
  unless const_defined?(:Formatter, false)
    module Formatter
      # an Integer in [0, n), a Float in [0, n) for a Float n, a member of a
      # Range, or a Float in [0, 1) for anything else, as CRuby gives
      def random_number(n = 0)
        if n.is_a?(Integer)
          return __por_random_float if n <= 0
          return __por_random_int(n)
        end
        if n.is_a?(Float)
          return __por_random_float if n <= 0
          return __por_random_float * n
        end
        if n.is_a?(Range)
          lo = n.begin
          hi = n.end
          if lo.is_a?(Integer) && hi.is_a?(Integer)
            hi -= 1 if n.exclude_end?
            return lo + __por_random_int(hi - lo + 1) if hi >= lo
          elsif lo.is_a?(Numeric) && hi.is_a?(Numeric) && hi > lo
            return lo + __por_random_float * (hi - lo)
          end
        end
        __por_random_float
      end

      def rand(n = 0)
        random_number(n)
      end

      private

      def __por_random_bytes(n)
        respond_to?(:gen_random, true) ? __send__(:gen_random, n) : bytes(n)
      end

      # uniform in [0, n): draw just enough bits, and draw again past n
      def __por_random_int(n)
        bits = (n - 1).bit_length
        return 0 if bits == 0
        len = (bits + 7) / 8
        excess = len * 8 - bits
        loop do
          v = 0
          s = __por_random_bytes(len)
          i = 0
          while i < len
            v = (v << 8) | s.getbyte(i)
            i += 1
          end
          v >>= excess
          return v if v < n
        end
      end

      # 53 random bits, as a Float in [0, 1)
      def __por_random_float
        __por_random_int(1 << 53) / 9007199254740992.0
      end
    end
  end
end
