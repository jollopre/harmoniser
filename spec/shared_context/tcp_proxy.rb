require "socket"

class SpecTcpProxy
  attr_reader :port

  def initialize(remote_host, remote_port)
    @remote_host = remote_host
    @remote_port = remote_port
    @port = 0
    @sockets = []
    @mutex = Mutex.new
    @server = nil
    @thread = nil
  end

  def start
    @server = TCPServer.new("127.0.0.1", @port)
    @port = @server.addr[1]
    server = @server
    @thread = Thread.new do
      loop do
        client = server.accept
        upstream = TCPSocket.new(@remote_host, @remote_port)
        @mutex.synchronize { @sockets << client << upstream }
        pipe(client, upstream)
        pipe(upstream, client)
      end
    rescue IOError, SystemCallError
      nil
    end
    self
  end

  def drop
    return unless @server

    close_quietly(@server)
    @server = nil
    @thread&.join(1)
    @thread = nil
    sockets = @mutex.synchronize { @sockets.dup.tap { @sockets.clear } }
    sockets.each { |socket| close_quietly(socket) }
  end

  def restore
    start unless @server
    self
  end

  private

  def pipe(source, destination)
    Thread.new do
      loop { destination.write(source.readpartial(65536)) }
    rescue
      close_quietly(source)
      close_quietly(destination)
    end
  end

  def close_quietly(socket)
    socket.close
  rescue IOError, SystemCallError
    nil
  end
end

RSpec.shared_context "tcp proxy" do
  let(:tcp_proxy) { SpecTcpProxy.new(host, 5672).start }
  let(:proxy_port) { tcp_proxy.port }

  after { tcp_proxy.drop }
end
