require "bunny"
require "rbconfig"
require "tempfile"
require "shared_context/tcp_proxy"

RSpec.describe "Resilience example", :e2e do
  include_context "tcp proxy"

  let(:host) { ENV.fetch("RABBITMQ_HOST") }
  let(:root) { File.expand_path("../..", __dir__) }
  let(:subscriber_log) { Tempfile.new("harmoniser") }
  let(:publisher_log) { Tempfile.new("publisher") }
  let(:broker) { Bunny.new(host: host, logger: Logger.new(IO::NULL)).tap(&:start) }
  let(:channel) { broker.create_channel }
  let(:proxied_env) { {"RABBITMQ_HOST" => "127.0.0.1", "RABBITMQ_PORT" => proxy_port.to_s} }

  def publish(event)
    @publisher.puts(event)
  end

  def wait_for_log(log, text, timeout: 15)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until File.read(log.path).include?(text)
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        raise "`#{text}` not logged within #{timeout}s:\nsubscriber:\n#{File.read(subscriber_log.path)}\npublisher:\n#{File.read(publisher_log.path)}"
      end

      sleep(0.05)
    end
  end

  def events(log)
    File.read(log.path).scan(/(?:processed|published|failed) event \d/)
  end

  def occurrences(log, text)
    File.read(log.path).scan(text).size
  end

  before do
    system({"RABBITMQ_HOST" => host}, RbConfig.ruby, "examples/resilience/topology.rb", chdir: root, exception: true)
    @subscriber_pid = spawn(
      proxied_env, RbConfig.ruby, "bin/harmoniser", "--require", "./examples/resilience/subscriber.rb",
      chdir: root, out: [subscriber_log.path, "a"], err: [:child, :out]
    )
    @publisher = IO.popen(
      [proxied_env, RbConfig.ruby, "examples/resilience/publisher.rb", chdir: root, out: [publisher_log.path, "a"], err: [:child, :out]],
      "w"
    )
    @publisher.sync = true
    wait_for_log(subscriber_log, "Subscribers registered")
  end

  after do
    @publisher.close unless @publisher.closed?
    begin
      Process.kill("TERM", @subscriber_pid)
      Process.wait(@subscriber_pid)
    rescue Errno::ESRCH, Errno::ECHILD
      nil
    end
    channel.queue_delete("tracking.shipment_dispatched")
    channel.exchange_delete("shipments")
    broker.close
    subscriber_log.close!
    publisher_log.close!
  end

  it "loses only the event published while the connection is down" do
    publish("event 1")
    wait_for_log(subscriber_log, "processed event 1")

    tcp_proxy.drop
    wait_for_log(subscriber_log, "Recovery attempt started")
    wait_for_log(publisher_log, "Recovery attempt started")
    publish("event 2")
    wait_for_log(publisher_log, "failed event 2")

    tcp_proxy.restore
    wait_for_log(subscriber_log, "Recovery completed")
    wait_for_log(publisher_log, "Recovery completed")
    publish("event 3")
    wait_for_log(subscriber_log, "processed event 3")

    expect(events(publisher_log)).to eq(["published event 1", "failed event 2", "published event 3"])
    expect(events(subscriber_log)).to eq(["processed event 1", "processed event 3"])
    [publisher_log, subscriber_log].each do |log|
      expect(occurrences(log, "Recovery attempt started")).to be >= 1
      expect(occurrences(log, "Recovery completed")).to eq(1)
    end
  end
end
