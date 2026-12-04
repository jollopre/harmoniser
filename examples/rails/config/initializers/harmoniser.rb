# Loaded by every Rails process (web, jobs, harmoniser server).
Harmoniser.configure do |config|
  config.connection_opts = {host: ENV.fetch("RABBITMQ_HOST", "localhost")}
end
