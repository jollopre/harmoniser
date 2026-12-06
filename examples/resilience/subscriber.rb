# Consumes with manual acks: a message being handled when the connection drops is redelivered instead of lost.
# Run: docker compose exec gem bundle exec bin/harmoniser --require ./examples/resilience/subscriber.rb
# Output:
#   processed <payload>
require_relative "config"

class TrackingSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "tracking.shipment_dispatched", no_ack: false

  def self.on_delivery(delivery_info, properties, payload)
    puts "processed #{payload}"
    delivery_info.channel.ack(delivery_info.delivery_tag)
  end
end
