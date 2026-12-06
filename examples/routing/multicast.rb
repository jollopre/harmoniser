# Topic exchange: a message reaches every queue whose binding pattern matches its routing key.
# Everything runs in one process and is declared auto-delete to keep the example short; see examples/separate_processes for the recommended shape.
# Run: docker compose exec gem bundle exec bin/harmoniser --require ./examples/routing/multicast.rb
# Output (order across queues may vary):
#   audit.order_events received: order 1 created
#   invoicing.order_created received: order 1 created
#   audit.order_events received: order 1 cancelled
require "bundler/setup"
require "harmoniser"

Harmoniser.configure do |config|
  config.connection_opts = {host: ENV.fetch("RABBITMQ_HOST", "localhost")}
  config.define_topology do |topology|
    topology
      .add_exchange(:topic, "order_events", auto_delete: true)
      .add_queue("audit.order_events", auto_delete: true)
      .add_queue("invoicing.order_created", auto_delete: true)
      .add_binding("order_events", "audit.order_events", routing_key: "order.*")
      .add_binding("order_events", "invoicing.order_created", routing_key: "order.created")
      .declare
  end
end

class OrderEventsPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "order_events"
end

class AuditSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "audit.order_events"

  def self.on_delivery(delivery_info, properties, payload)
    puts "audit.order_events received: #{payload}"
  end
end

class InvoicingSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "invoicing.order_created"

  def self.on_delivery(delivery_info, properties, payload)
    puts "invoicing.order_created received: #{payload}"
  end
end

OrderEventsPublisher.publish("order 1 created", routing_key: "order.created")
OrderEventsPublisher.publish("order 1 cancelled", routing_key: "order.cancelled")
