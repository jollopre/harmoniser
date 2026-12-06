require "bundler/setup"
require "harmoniser"

Harmoniser.configure do |config|
  config.connection_opts = {
    host: ENV.fetch("RABBITMQ_HOST", "localhost"),
    port: Integer(ENV.fetch("RABBITMQ_PORT", 5672)),
    network_recovery_interval: 1
  }
end
