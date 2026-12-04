# Direct exchange: a message with no matching queue is dropped silently unless published with mandatory: true, in which case the broker returns it.
# Everything runs in one process and is declared auto-delete to keep the example short; see examples/separate_processes for the recommended shape.
# Run: docker compose exec gem bundle exec bin/harmoniser --require ./examples/routing/unroutable.rb
# Output:
#   accounting.refund_issued received: refund 1 issued
# Log (WARN, from the mandatory publish only):
#   Default on_return handler executed for exchange: ...
require "bundler/setup"
require "harmoniser"

Harmoniser.configure do |config|
  config.connection_opts = {host: ENV.fetch("RABBITMQ_HOST", "localhost")}
  config.define_topology do |topology|
    topology
      .add_exchange(:direct, "refunds", auto_delete: true)
      .add_queue("accounting.refund_issued", auto_delete: true)
      .add_binding("refunds", "accounting.refund_issued", routing_key: "refund.issued")
      .declare
  end
end

class RefundsPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "refunds"
end

class AccountingSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "accounting.refund_issued"

  def self.on_delivery(delivery_info, properties, payload)
    puts "accounting.refund_issued received: #{payload}"
  end
end

RefundsPublisher.publish("refund 1 issued", routing_key: "refund.issued")
RefundsPublisher.publish("refund 2 rejected, dropped", routing_key: "refund.rejected")
RefundsPublisher.publish("refund 3 rejected, returned", routing_key: "refund.rejected", mandatory: true)
