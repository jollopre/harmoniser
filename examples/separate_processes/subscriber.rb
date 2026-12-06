# Consumes the messages waiting in the durable queue.
# Run: docker compose exec gem bundle exec bin/harmoniser --require ./examples/separate_processes/subscriber.rb
# Output:
#   ledger.payment_succeeded received: payment 1 succeeded
require_relative "config"

class LedgerSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "ledger.payment_succeeded"

  def self.on_delivery(delivery_info, properties, payload)
    puts "ledger.payment_succeeded received: #{payload}"
  end
end
