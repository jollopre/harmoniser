# Asserts what a publisher sent, in mock mode, without a broker.
# Run: docker compose exec gem bundle exec ruby examples/testing/publisher.rb
# Output:
#   published_messages match
require "bundler/setup"
require "harmoniser"
require "harmoniser/mock"

Harmoniser::Mock.mock!
Harmoniser.default_configuration

class OrdersPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "orders"
end

exchange = OrdersPublisher.publish("order 1 created", routing_key: "order.created")

expected = [{payload: "order 1 created", opts: {routing_key: "order.created"}}]
raise "unexpected messages: #{exchange.published_messages}" unless exchange.published_messages == expected

puts "published_messages match"
