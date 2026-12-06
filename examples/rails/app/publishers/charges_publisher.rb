# Used by the web and job processes.
class ChargesPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "payments"

  def self.succeeded(charge)
    publish(charge.to_json, routing_key: "charge.succeeded")
  end
end
