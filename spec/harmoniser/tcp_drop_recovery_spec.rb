require "securerandom"
require "harmoniser/connection"
require "harmoniser/subscriber"
require "harmoniser/publisher"
require "shared_context/configurable"
require "shared_context/connection_recovery"
require "shared_context/tcp_proxy"

RSpec.describe "Recovery after a TCP-level connection drop" do
  include_context "configurable"
  include_context "connection recovery"
  include_context "tcp proxy"

  let(:proxied_connection_opts) do
    recoverable_connection_opts.merge(host: "127.0.0.1", port: proxy_port)
  end
  let(:helper) { Bunny.new(host: host, logger: Logger.new(IO::NULL)).tap(&:start) }
  let(:helper_channel) { helper.create_channel }
  let(:deliveries) { Thread::Queue.new }
  let(:outage) { 0.5 }

  def monotonic_now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  def wait_until(timeout: 10, message: "condition not met")
    deadline = monotonic_now + timeout
    until yield
      raise message if monotonic_now >= deadline

      sleep(0.02)
    end
  end

  describe "a subscriber" do
    let(:connection) { Harmoniser::Connection.new(proxied_connection_opts).tap(&:start) }
    let(:channel) { connection.create_channel }
    let(:queue_name) { "tcp_drop_subscriber_#{SecureRandom.hex(6)}" }

    let!(:previous_registry) { Harmoniser::Subscriber.instance_variable_get(:@registry) }

    before do
      Harmoniser::Subscriber.instance_variable_set(:@registry, nil)
      helper_channel.queue(queue_name)
    end

    after do
      connection.close
      helper_channel.queue_delete(queue_name) if helper.queue_exists?(queue_name)
      helper.close
      Harmoniser::Subscriber.instance_variable_set(:@registry, previous_registry)
    end

    it "keeps the same consumer and delivers messages once the link returns" do
      name = queue_name
      sink = deliveries
      subscriber = Class.new do
        include Harmoniser::Subscriber
        harmoniser_subscriber queue_name: name, no_ack: true
        define_singleton_method(:on_delivery) { |_delivery_info, _properties, payload| sink.push(payload) }
      end
      consumer = subscriber.harmoniser_subscriber_start(channel: channel)
      consumer_tag = consumer.consumer_tag

      tcp_proxy.drop
      sleep(outage)
      tcp_proxy.restore
      wait_for_recovery

      expect(channel.consumers[consumer_tag]).to equal(consumer)
      expect(consumer.consumer_tag).to eq(consumer_tag)
      expect(channel).to be_open

      helper_channel.default_exchange.publish("after tcp drop", routing_key: queue_name)
      expect(deliveries.pop(timeout: 10)).to eq("after tcp drop")
    end
  end

  describe "a publisher" do
    let(:exchange_name) { "tcp_drop_publisher_x_#{SecureRandom.hex(6)}" }
    let(:queue_name) { "tcp_drop_publisher_q_#{SecureRandom.hex(6)}" }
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
      Harmoniser.configuration.connection_opts = proxied_connection_opts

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
      deadline = monotonic_now + timeout
      until pending.empty?
        remaining = deadline - monotonic_now
        raise "missing deliveries after #{timeout}s: #{pending.inspect}" if remaining <= 0

        payload = deliveries.pop(timeout: remaining)
        pending.delete(payload)
      end
    end

    it "raises while the link is down and resumes on the same channel once it returns" do
      exchange = publisher_class.publish("before drop")
      channel = exchange.channel
      await_payloads(["before drop"])

      tcp_proxy.drop
      wait_until(message: "connection never noticed the drop") { !Harmoniser::Publisher.connection.open? }

      expect { publisher_class.publish("while down") }.to raise_error(Bunny::Exception)

      sleep(outage)
      tcp_proxy.restore
      wait_for_recovery

      after_recovery = Array.new(5) { |i| "after tcp drop #{i}" }
      exchanges = after_recovery.map { |payload| publisher_class.publish(payload) }

      expect(exchanges).to all(equal(exchange))
      expect(exchange.channel).to equal(channel)
      expect(channel).to be_open
      await_payloads(after_recovery)
    end
  end
end
