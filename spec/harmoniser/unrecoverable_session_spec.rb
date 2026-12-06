require "harmoniser/connection"
require "shared_context/configurable"

RSpec.describe "Unrecoverable Bunny session in server mode" do
  include_context "configurable"

  let(:error_handler) { instance_double(Harmoniser::ErrorHandler, handle_error: nil) }
  let(:target) do
    Thread.new do
      Thread.current.report_on_exception = false
      sleep
    end
  end
  let(:session_error_handler) { Harmoniser::SessionErrorHandler.new(error_handler: error_handler, thread: target) }
  let(:connection) do
    Harmoniser::Connection.new(
      Harmoniser::Connection::DEFAULT_CONNECTION_OPTS.merge(host: host, continuation_timeout: 1000, session_error_handler: session_error_handler),
      error_handler: error_handler,
      logger: Logger.new(IO::NULL)
    ).tap(&:start)
  end
  let(:transport) { connection.instance_variable_get(:@bunny).transport }

  before { allow(Harmoniser).to receive(:server?).and_return(true) }

  after do
    reap(target)
    @trigger&.kill
    connection.close
  end

  def reap(thread)
    thread.kill.join(5)
  rescue Bunny::NetworkFailure
    nil
  end

  it "reports the failure and raises it in the target thread when the network loop fails unexpectedly" do
    allow(transport).to receive(:read_next_frame).and_raise(Bunny::NoFinalOctetError)
    @trigger = Thread.new do
      Thread.current.report_on_exception = false
      connection.create_channel
    end

    raised = begin
      target.join(10) || :timeout
    rescue Bunny::NetworkFailure => e
      e
    end

    expect(raised).to be_a(Bunny::NetworkFailure)
    expect(raised.cause).to be_a(Bunny::NoFinalOctetError)
    expect(error_handler).to have_received(:handle_error)
      .with(raised, {description: "Connection is not recoverable"})
  end
end
