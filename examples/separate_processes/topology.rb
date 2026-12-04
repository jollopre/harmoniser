# Declares the durable topology once, e.g. at deploy time.
# Run: docker compose exec gem bundle exec ruby examples/separate_processes/topology.rb
# Output: none
# Cleanup afterwards: rabbitmqctl delete_queue ledger.payment_succeeded && rabbitmqadmin delete exchange name=payments
require_relative "config"

Harmoniser.configuration.define_topology do |topology|
  topology
    .add_exchange(:topic, "payments", durable: true)
    .add_queue("ledger.payment_succeeded", durable: true)
    .add_binding("payments", "ledger.payment_succeeded", routing_key: "payment.succeeded")
    .declare
end
