# Direct exchange: each message reaches exactly one queue, chosen by its routing key.
# Everything runs in one process and is declared auto-delete to keep the example short; see examples/separate_processes for the recommended shape.
# Run: docker compose exec gem bundle exec bin/harmoniser --require ./examples/routing/unicast.rb
# Output:
#   billing.order_created received: order 1 created
#   shipping.order_shipped received: order 1 shipped
require "bundler/setup"
require "harmoniser"

Harmoniser.configure do |config|
  config.connection_opts = {host: ENV.fetch("RABBITMQ_HOST", "localhost")}
  config.define_topology do |topology|
    topology
      .add_exchange(:direct, "orders", auto_delete: true)
      .add_queue("billing.order_created", auto_delete: true)
      .add_queue("shipping.order_shipped", auto_delete: true)
      .add_binding("orders", "billing.order_created", routing_key: "order.created")
      .add_binding("orders", "shipping.order_shipped", routing_key: "order.shipped")
      .declare
  end
end

class OrdersPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "orders"
end

class BillingSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "billing.order_created"

  def self.on_delivery(delivery_info, properties, payload)
    puts "billing.order_created received: #{payload}"
  end
end

class ShippingSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "shipping.order_shipped"

  def self.on_delivery(delivery_info, properties, payload)
    puts "shipping.order_shipped received: #{payload}"
  end
end

OrdersPublisher.publish("order 1 created", routing_key: "order.created")
OrdersPublisher.publish("order 1 shipped", routing_key: "order.shipped")
