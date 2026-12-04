# Fanout exchange: every bound queue receives every message; routing keys are ignored.
# Everything runs in one process and is declared auto-delete to keep the example short; see examples/separate_processes for the recommended shape.
# Run: docker compose exec gem bundle exec bin/harmoniser --require ./examples/routing/broadcast.rb
# Output (any order):
#   billing.announcements received: maintenance tonight
#   shipping.announcements received: maintenance tonight
#   audit.announcements received: maintenance tonight
require "bundler/setup"
require "harmoniser"

Harmoniser.configure do |config|
  config.connection_opts = {host: ENV.fetch("RABBITMQ_HOST", "localhost")}
  config.define_topology do |topology|
    topology
      .add_exchange(:fanout, "announcements", auto_delete: true)
      .add_queue("billing.announcements", auto_delete: true)
      .add_queue("shipping.announcements", auto_delete: true)
      .add_queue("audit.announcements", auto_delete: true)
      .add_binding("announcements", "billing.announcements")
      .add_binding("announcements", "shipping.announcements")
      .add_binding("announcements", "audit.announcements")
      .declare
  end
end

class AnnouncementsPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "announcements"
end

class BillingSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "billing.announcements"

  def self.on_delivery(delivery_info, properties, payload)
    puts "billing.announcements received: #{payload}"
  end
end

class ShippingSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "shipping.announcements"

  def self.on_delivery(delivery_info, properties, payload)
    puts "shipping.announcements received: #{payload}"
  end
end

class AuditSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "audit.announcements"

  def self.on_delivery(delivery_info, properties, payload)
    puts "audit.announcements received: #{payload}"
  end
end

AnnouncementsPublisher.publish("maintenance tonight")
