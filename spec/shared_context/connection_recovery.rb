require "harmoniser/connection"
require "shared_context/rabbitmq_management"

RSpec.shared_context "connection recovery" do
  include_context "rabbitMQ management"

  let(:recovery_events) { Thread::Queue.new }
  let(:recoverable_connection_opts) do
    Harmoniser::Connection::DEFAULT_CONNECTION_OPTS.merge(
      host: host,
      network_recovery_interval: 0.1,
      recovery_attempt_started: proc { recovery_events.push(:started) },
      recovery_completed: proc { recovery_events.push(:completed) }
    )
  end

  def wait_for_recovery(timeout: 10)
    seen = []
    loop do
      event = recovery_events.pop(timeout: timeout)
      expect(event).not_to be_nil, "timed out waiting for recovery, saw #{seen.inspect}"
      seen << event
      break if event == :completed
    end
    seen
  end
end
