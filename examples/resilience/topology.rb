# Declares the durable topology once, e.g. at deploy time.
# Run: docker compose exec gem bundle exec ruby examples/resilience/topology.rb
# Output: none
# Cleanup afterwards: rabbitmqctl delete_queue tracking.shipment_dispatched && rabbitmqadmin delete exchange name=shipments
require_relative "config"

Harmoniser.configuration.define_topology do |topology|
  topology
    .add_exchange(:topic, "shipments", durable: true)
    .add_queue("tracking.shipment_dispatched", durable: true)
    .add_binding("shipments", "tracking.shipment_dispatched", routing_key: "shipment.dispatched")
    .declare
end
