# A minimal HTTP/1.1 server for a Rack app, over picoruby-socket's
# TCPServer. Puma is a C extension and WEBrick wants IO.select and the full
# Socket API, so neither loads on PicoRuby. One request per connection
# (Connection: close), served in turn by the calling task.
require "socket"
require "stringio"

module PicoRubyOnRails
  class HTTPServer
    STATUS_TEXT = {
      200 => "OK", 201 => "Created", 204 => "No Content",
      301 => "Moved Permanently", 302 => "Found", 303 => "See Other", 304 => "Not Modified",
      400 => "Bad Request", 403 => "Forbidden", 404 => "Not Found", 406 => "Not Acceptable",
      422 => "Unprocessable Content", 500 => "Internal Server Error",
    }

    def self.run(app, host: "127.0.0.1", port: 3000, log: $stderr)
      new(app, host, port, log).start
    end

    def initialize(app, host, port, log)
      @app = app
      @host = host
      @port = port
      @log = log
    end

    def start
      server = TCPServer.new(@host, @port)
      @log.puts "* Listening on http://#{@host}:#{@port}  (Ctrl-C to stop)"
      server.accept_loop do |client|
        begin
          serve(client)
        rescue Exception => e
          raise if e.is_a?(Interrupt)
          report(client, e)
        ensure
          client.close unless client.closed?
        end
      end
    rescue Interrupt
      @log.puts "\n* Stopped"
    end

    private

    # An exception out of the app: a plain 500 to the client, the
    # backtrace to the log
    def report(client, e)
      text = "#{e.class}: #{e.message}"
      @log.puts text
      bt = e.backtrace || []
      i = 0
      while i < bt.size && i < 20
        @log.puts "  #{bt[i]}"
        i += 1
      end
      body = "#{text}\n"
      client.write("HTTP/1.1 500 Internal Server Error\r\ncontent-type: text/plain\r\ncontent-length: #{body.bytesize}\r\nconnection: close\r\n\r\n#{body}") unless client.closed?
    rescue StandardError
      nil
    end

    def serve(client)
      buf = +""
      head_end = nil
      while (head_end = buf.index("\r\n\r\n")).nil?
        buf << client.readpartial(4096)
      end
      lines = buf.byteslice(0, head_end).split("\r\n")
      body = buf.byteslice(head_end + 4, buf.bytesize) || +""
      method, target, version = lines[0].split(" ", 3)
      path, query = target.split("?", 2)
      env = {
        "REQUEST_METHOD" => method,
        "SCRIPT_NAME" => "",
        "PATH_INFO" => path,
        "QUERY_STRING" => query || "",
        "SERVER_NAME" => @host,
        "SERVER_PORT" => @port.to_s,
        "SERVER_PROTOCOL" => version || "HTTP/1.0",
        "REMOTE_ADDR" => (client.remote_host rescue "127.0.0.1"),
        "rack.url_scheme" => "http",
        "rack.errors" => @log,
      }
      i = 1
      n = lines.size
      while i < n
        name, value = lines[i].split(":", 2)
        if value
          key = name.strip.upcase.tr("-", "_")
          value = value.strip
          case key
          when "CONTENT_TYPE", "CONTENT_LENGTH" then env[key] = value
          else env["HTTP_#{key}"] = value
          end
        end
        i += 1
      end
      if (host = env["HTTP_HOST"])
        name, port = host.split(":", 2)
        env["SERVER_NAME"] = name
        env["SERVER_PORT"] = port if port
      end
      length = env["CONTENT_LENGTH"].to_i
      while body.bytesize < length
        body << client.readpartial(length - body.bytesize)
      end
      env["rack.input"] = StringIO.new(body)

      started = Time.now
      status, headers, rack_body = @app.call(env)
      status = status.to_i
      out = +"HTTP/1.1 #{status} #{STATUS_TEXT[status] || "Unknown"}\r\n"
      headers.each do |k, v| # a Rack headers Hash has no indexed form
        vs = v.is_a?(Array) ? v : v.to_s.split("\n")
        j = 0
        while j < vs.size
          out << "#{k}: #{vs[j]}\r\n"
          j += 1
        end
      end
      out << "connection: close\r\n\r\n"
      client.write(out)
      if method != "HEAD"
        rack_body.each { |chunk| client.write(chunk) } # Rack bodies are only guaranteed #each
      end
      rack_body.close if rack_body.respond_to?(:close)
      @log.puts "#{method} #{target} -> #{status} (#{((Time.now - started) * 1000).round}ms)"
    end
  end
end
