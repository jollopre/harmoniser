require "securerandom"
require "harmoniser/connection"
require "harmoniser/subscriber"
require "shared_context/connection_recovery"

RSpec.describe "A subscriber consumer after a connection recovery" do
  include_context "connection recovery"

  let(:connection) { Harmoniser::Connection.new(recoverable_connection_opts).tap(&:start) }
  let(:publisher) { Bunny.new(host: host, logger: Logger.new(IO::NULL)).tap(&:start) }
  let(:publisher_channel) { publisher.create_channel }
  let(:queue_name) { "consumer_recovery_#{SecureRandom.hex(6)}" }
  let(:channel) { connection.create_channel }
  let(:deliveries) { Thread::Queue.new }
  let(:cancellations) { Thread::Queue.new }

  let!(:previous_registry) { Harmoniser::Subscriber.instance_variable_get(:@registry) }

  before do
    Harmoniser::Subscriber.instance_variable_set(:@registry, nil)
    publisher_channel.queue(queue_name)
  end

  after do
    connection.close
    publisher_channel.queue_delete(queue_name) if publisher.queue_exists?(queue_name)
    publisher.close
    Harmoniser::Subscriber.instance_variable_set(:@registry, previous_registry)
  end

  def build_subscriber(queue_name, deliveries:, cancellations:)
    Class.new do
      include Harmoniser::Subscriber
      harmoniser_subscriber queue_name: queue_name, no_ack: true
      define_singleton_method(:on_delivery) { |_delivery_info, _properties, payload| deliveries.push(payload) }
      define_singleton_method(:on_cancellation) { |basic_cancel| cancellations.push(basic_cancel.consumer_tag) }
    end
  end

  it "recovers the same consumer instance with its consumer tag and keeps delivering messages" do
    subscriber = build_subscriber(queue_name, deliveries: deliveries, cancellations: cancellations)
    consumer = subscriber.harmoniser_subscriber_start(channel: channel)
    consumer_tag = consumer.consumer_tag

    force_close_connection(connection)
    wait_for_recovery

    expect(channel.consumers[consumer_tag]).to equal(consumer)
    expect(subscriber.instance_variable_get(:@harmoniser_consumer)).to equal(consumer)
    expect(consumer.consumer_tag).to eq(consumer_tag)

    publisher_channel.default_exchange.publish("after recovery", routing_key: queue_name)
    expect(deliveries.pop(timeout: 10)).to eq("after recovery")
  end

  it "keeps running on_cancellation after recovery" do
    subscriber = build_subscriber(queue_name, deliveries: deliveries, cancellations: cancellations)
    consumer_tag = subscriber.harmoniser_subscriber_start(channel: channel).consumer_tag

    force_close_connection(connection)
    wait_for_recovery

    publisher_channel.queue_delete(queue_name)
    expect(cancellations.pop(timeout: 10)).to eq(consumer_tag)
  end

  it "stops the subscriber after recovery" do
    subscriber = build_subscriber(queue_name, deliveries: deliveries, cancellations: cancellations)
    consumer_tag = subscriber.harmoniser_subscriber_start(channel: channel).consumer_tag

    force_close_connection(connection)
    wait_for_recovery

    expect { subscriber.harmoniser_subscriber_stop }.not_to raise_error
    expect(channel.consumers).not_to have_key(consumer_tag)

    publisher_channel.default_exchange.publish("after stop", routing_key: queue_name)
    expect(deliveries.pop(timeout: 1)).to be_nil
  end
end
