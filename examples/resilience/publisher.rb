# Publishes one message per line read from stdin. Harmoniser reconnects on its own, but a publish made while the
# connection is recovering raises: it is the application's to retry or drop, here it is reported and dropped.
# Run: docker compose exec -it gem bundle exec ruby examples/resilience/publisher.rb (type a line per message)
# Output:
#   published <line>
#   failed <line>: cannot use a closed channel! Channel id: 1 (Bunny::ChannelAlreadyClosed)
require_relative "config"

class ShipmentsPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "shipments"
end

$stdout.sync = true

$stdin.each_line(chomp: true) do |line|
  ShipmentsPublisher.publish(line, routing_key: "shipment.dispatched")
  puts "published #{line}"
rescue Bunny::Exception => e
  puts "failed #{line}: #{e.detailed_message}"
end
