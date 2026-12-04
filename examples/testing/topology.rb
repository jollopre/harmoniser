# Asserts what a topology declared, in mock mode, without a broker.
# Run: docker compose exec gem bundle exec ruby examples/testing/topology.rb
# Output:
#   declared topology matches
require "bundler/setup"
require "harmoniser"
require "harmoniser/mock"

Harmoniser::Mock.mock!
Harmoniser.default_configuration

topology = Harmoniser.configuration.define_topology do |t|
  t
    .add_exchange(:direct, "orders")
    .add_queue("billing.order_created")
    .add_binding("orders", "billing.order_created", routing_key: "order.created")
    .declare
end

channel = topology.declared_channel
raise "exchange missing" unless channel.exchanges["orders"]&.type == :direct
raise "queue missing" unless channel.queues.key?("billing.order_created")
raise "binding missing" unless channel.bindings.map { _1[:opts] } == [{routing_key: "order.created"}]

puts "declared topology matches"
