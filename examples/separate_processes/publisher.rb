# Publishes one message; this could be any Ruby process (web server, job, console) and needs no harmoniser process.
# Run: docker compose exec gem bundle exec ruby examples/separate_processes/publisher.rb
# Output: none
require_relative "config"

class PaymentsPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "payments"
end

PaymentsPublisher.publish("payment 1 succeeded", routing_key: "payment.succeeded")
