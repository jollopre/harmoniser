require "securerandom"
require "harmoniser/publisher"
require "shared_context/configurable"
require "shared_context/connection_recovery"

RSpec.describe "Publishing across a broker-forced connection close" do
  include_context "configurable"
  include_context "connection recovery"

  let(:helper) { Bunny.new(host: host, logger: Logger.new(IO::NULL)).tap(&:start) }
  let(:helper_channel) { helper.create_channel }
  let(:exchange_name) { "publisher_recovery_x_#{SecureRandom.hex(6)}" }
  let(:queue_name) { "publisher_recovery_q_#{SecureRandom.hex(6)}" }
  let(:deliveries) { Thread::Queue.new }
  let(:publisher_class) do
    name = exchange_name
    Class.new do
      include Harmoniser::Publisher
      harmoniser_publisher exchange_name: name
    end
  end

  let!(:previous_connection_opts) { Harmoniser.configuration.connection_opts }
  let!(:had_connection) { Harmoniser::Publisher.instance_variable_defined?(:@connection) }
  let!(:previous_connection) { Harmoniser::Publisher.instance_variable_get(:@connection) }

  before do
    Harmoniser::Publisher.remove_instance_variable(:@connection) if had_connection
    Harmoniser.configuration.connection_opts = recoverable_connection_opts

    exchange = helper_channel.direct(exchange_name)
    queue = helper_channel.queue(queue_name)
    queue.bind(exchange, routing_key: "")
    queue.subscribe { |_delivery_info, _properties, payload| deliveries.push(payload) }
  end

  after do
    if Harmoniser::Publisher.instance_variable_defined?(:@connection)
      Harmoniser::Publisher.connection.close
      Harmoniser::Publisher.remove_instance_variable(:@connection)
    end
    Harmoniser::Publisher.instance_variable_set(:@connection, previous_connection) if had_connection
    Harmoniser.configuration.instance_variable_set(:@connection_opts, previous_connection_opts)

    helper_channel.queue_delete(queue_name)
    helper_channel.exchange_delete(exchange_name)
    helper.close
  end

  def await_payloads(expected, timeout: 10)
    pending = expected.dup
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until pending.empty?
      remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      raise "missing deliveries after #{timeout}s: #{pending.inspect}" if remaining <= 0

      payload = deliveries.pop(timeout: remaining)
      pending.delete(payload)
    end
  end

  it "resumes publishing on the same channel after the connection recovers" do
    exchange = publisher_class.publish("before close")
    channel = exchange.channel
    await_payloads(["before close"])

    errors = Thread::Queue.new
    stop = false
    publisher_thread = Thread.new do
      sequence = 0
      until stop
        begin
          publisher_class.publish("during #{sequence += 1}")
        rescue => e
          errors.push(e)
        end
        sleep(0.01)
      end
    end

    force_close_connection(Harmoniser::Publisher.connection)
    events = wait_for_recovery
    after_recovery = Array.new(10) { |i| "after recovery #{i}" }
    exchanges = after_recovery.map { |payload| publisher_class.publish(payload) }
    stop = true
    expect(publisher_thread.join(10)).not_to be_nil

    raised = []
    raised << errors.pop until errors.empty?

    expect(raised).not_to be_empty
    expect(raised).to all(be_a(Bunny::Exception))
    expect(events.count(:completed)).to eq(1)
    expect(recovery_events.pop(timeout: 1)).not_to eq(:completed)
    expect(exchanges).to all(equal(exchange))
    expect(exchange.channel).to equal(channel)
    expect(channel).to be_open
    await_payloads(after_recovery)
  end
end
