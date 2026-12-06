# Two classes that are both publisher and subscriber bounce a message back and forth until hop 5.
# Publishers and subscribers use separate connections even in one process; topology is declared here on every boot only for brevity.
# Run: docker compose exec gem bundle exec bin/harmoniser --require ./examples/single_process/ping_pong.rb
# Output:
#   ping received hop 1
#   pong received hop 2
#   ping received hop 3
#   pong received hop 4
#   ping received hop 5
require "bundler/setup"
require "harmoniser"

Harmoniser.configure do |config|
  config.connection_opts = {host: ENV.fetch("RABBITMQ_HOST", "localhost")}
  config.define_topology do |topology|
    topology
      .add_exchange(:direct, "ping_pong", auto_delete: true)
      .add_queue("ping", auto_delete: true)
      .add_queue("pong", auto_delete: true)
      .add_binding("ping_pong", "ping", routing_key: "ping")
      .add_binding("ping_pong", "pong", routing_key: "pong")
      .declare
  end
end

class Ping
  include Harmoniser::Publisher
  include Harmoniser::Subscriber
  harmoniser_publisher exchange_name: "ping_pong"
  harmoniser_subscriber queue_name: "ping"

  def self.on_delivery(delivery_info, properties, payload)
    puts "ping received hop #{payload}"
    publish((payload.to_i + 1).to_s, routing_key: "pong") if payload.to_i < 5
  end
end

class Pong
  include Harmoniser::Publisher
  include Harmoniser::Subscriber
  harmoniser_publisher exchange_name: "ping_pong"
  harmoniser_subscriber queue_name: "pong"

  def self.on_delivery(delivery_info, properties, payload)
    puts "pong received hop #{payload}"
    Ping.publish((payload.to_i + 1).to_s, routing_key: "ping") if payload.to_i < 5
  end
end

Ping.publish("1", routing_key: "ping")
