require "harmoniser/channel"

RSpec.describe Harmoniser::Channel do
  describe "on_error_callback when the broker closes the channel" do
    let(:connection) do
      Harmoniser::Connection.new(Harmoniser::Connection::DEFAULT_CONNECTION_OPTS.merge(host: ENV.fetch("RABBITMQ_HOST")), logger: Logger.new(IO::NULL)).tap(&:start)
    end
    let(:bunny_session) { connection.instance_variable_get(:@bunny) }
    let(:reader_loop_thread) { bunny_session.instance_variable_get(:@reader_loop).instance_variable_get(:@thread) }
    let(:warnings) { Thread::Queue.new }
    let(:logger) do
      Logger.new(IO::NULL).tap do |logger|
        allow(logger).to receive(:warn).and_wrap_original do |original, message, *args|
          warnings << [message, Thread.current] if message.to_s.include?("Default on_error handler executed for channel")
          original.call(message, *args)
        end
      end
    end
    let(:channel) { described_class.new(connection.create_channel, logger: logger) }

    before do
      allow(Harmoniser).to receive(:server?).and_return(false)
      allow(Process).to receive(:kill)
    end

    after { connection.close }

    it "runs the on_error callback outside the reader loop when the broker closes the channel" do
      reader_thread = reader_loop_thread

      channel.bunny_channel.ack(999)

      warning = warnings.pop(timeout: 5)
      expect(warning).not_to be_nil
      message, callback_thread = warning

      expect(message).to include("reply_code = `406`")
      expect(message).to match(/reply_text = `[^`]*unknown delivery tag/)
      expect(callback_thread).not_to eq(reader_thread)
      expect(callback_thread).not_to eq(Thread.current)
      expect(channel.bunny_channel).to be_closed
      expect(connection).to be_open
      expect(Process).not_to have_received(:kill)
    end
  end
end
