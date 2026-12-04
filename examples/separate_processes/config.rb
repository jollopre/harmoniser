require "bundler/setup"
require "harmoniser"

Harmoniser.configure do |config|
  config.connection_opts = {host: ENV.fetch("RABBITMQ_HOST", "localhost")}
end
