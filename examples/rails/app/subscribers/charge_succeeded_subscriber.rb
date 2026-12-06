# Used by the harmoniser server process: bundle exec harmoniser --require .
class ChargeSucceededSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "ledger.charge_succeeded"

  def self.on_delivery(delivery_info, properties, payload)
    Rails.logger.info("ledger.charge_succeeded received: #{payload}")
  end
end
