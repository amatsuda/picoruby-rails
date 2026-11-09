# ActionView::Helpers::CaptureHelper#capture forwards its anonymous * and **
# from inside a block (yield(*, **)), which the compiler got wrong: the *
# came out as self and the ** raised TypeError. The same method with named
# arguments. Sent upstream (mruby/mruby, anon-splat-in-block); drops out
# once the compiler has the fix.
module PicoRubyOnRails
  def self.anonymous_splat_in_block_works?
    m = Module.new do
      def self.run = yield
      def self.fwd(*, **) = run { [*] }
    end
    m.fwd(1) == [1]
  rescue StandardError
    false
  end
end

unless PicoRubyOnRails.anonymous_splat_in_block_works?
  module ActionView
    module Helpers
      module CaptureHelper
        def capture(*args, **kwargs, &block)
          value = nil
          @output_buffer ||= ActionView::OutputBuffer.new
          buffer = @output_buffer.capture { value = yield(*args, **kwargs) }

          string = if @output_buffer.equal?(value)
            buffer
          else
            buffer.presence || value
          end

          case string
          when OutputBuffer
            string.to_s
          when ActiveSupport::SafeBuffer
            string
          when String
            ERB::Util.html_escape(string)
          end
        end
      end
    end
  end
end
