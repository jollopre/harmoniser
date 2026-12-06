# Run once, e.g. at deploy time: bin/rails harmoniser:topology
namespace :harmoniser do
  task topology: :environment do
    Harmoniser.configuration.define_topology do |topology|
      topology
        .add_exchange(:topic, "payments", durable: true)
        .add_queue("ledger.charge_succeeded", durable: true)
        .add_binding("payments", "ledger.charge_succeeded", routing_key: "charge.succeeded")
        .declare
    end
  end
end
