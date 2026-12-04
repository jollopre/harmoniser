require "securerandom"
require "harmoniser/connection"
require "harmoniser/subscriber"
require "shared_context/connection_recovery"

RSpec.describe "Acking a delivery tag received before a connection recovery" do
  include_context "connection recovery"

  let(:connection) { Harmoniser::Connection.new(recoverable_connection_opts).tap(&:start) }
  let(:publisher) { Bunny.new(host: host, logger: Logger.new(IO::NULL)).tap(&:start) }
  let(:publisher_channel) { publisher.create_channel }
  let(:queue_a) { "stale_tag_a_#{SecureRandom.hex(6)}" }
  let(:queue_b) { "stale_tag_b_#{SecureRandom.hex(6)}" }
  let(:deliveries_a) { Thread::Queue.new }
  let(:deliveries_b) { Thread::Queue.new }
  let(:shared_channel) { connection.create_channel(nil, 2, false, 60) }

  let!(:previous_registry) { Harmoniser::Subscriber.instance_variable_get(:@registry) }

  before do
    Harmoniser::Subscriber.instance_variable_set(:@registry, nil)
    publisher_channel.queue(queue_a)
    publisher_channel.queue(queue_b)
  end

  after do
    connection.close
    publisher_channel.queue_delete(queue_a)
    publisher_channel.queue_delete(queue_b)
    publisher.close
    Harmoniser::Subscriber.instance_variable_set(:@registry, previous_registry)
  end

  def build_subscriber(queue_name, &on_delivery)
    Class.new do
      include Harmoniser::Subscriber
      harmoniser_subscriber queue_name: queue_name, no_ack: false
      define_singleton_method(:on_delivery, &on_delivery)
    end
  end

  def message_count(queue_name)
    channel = publisher.create_channel
    channel.queue(queue_name, passive: true).message_count
  ensure
    channel&.close
  end

  def wait_until(timeout: 5)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until yield
      raise "condition not met within #{timeout}s" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
      sleep(0.05)
    end
  end

  it "keeps the shared channel open when acking a delivery tag from before recovery" do
    deliveries_a = self.deliveries_a
    deliveries_b = self.deliveries_b
    subscriber_a = build_subscriber(queue_a) { |delivery_info, _properties, _payload| deliveries_a.push(delivery_info) }
    subscriber_b = build_subscriber(queue_b) do |delivery_info, _properties, payload|
      deliveries_b.push(payload)
      delivery_info.channel.ack(delivery_info.delivery_tag)
    end
    [subscriber_a, subscriber_b].each { |klass| klass.harmoniser_subscriber_start(channel: shared_channel) }

    publisher_channel.default_exchange.publish("before recovery", routing_key: queue_a)
    stale = deliveries_a.pop(timeout: 10)
    expect(stale).not_to be_nil

    force_close_connection(connection)
    wait_for_recovery

    redelivered = deliveries_a.pop(timeout: 10)
    expect(redelivered).not_to be_nil
    expect(redelivered.redelivered?).to be(true)
    expect(redelivered.delivery_tag).to be > stale.delivery_tag

    expect { shared_channel.ack(stale.delivery_tag) }.not_to raise_error
    shared_channel.basic_qos(1)
    expect(shared_channel).to be_open

    shared_channel.ack(redelivered.delivery_tag)
    publisher_channel.default_exchange.publish("after recovery", routing_key: queue_b)
    expect(deliveries_b.pop(timeout: 10)).to eq("after recovery")
    expect(shared_channel).to be_open

    wait_until { message_count(queue_a).zero? }
    expect(message_count(queue_a)).to eq(0)
  end
end
