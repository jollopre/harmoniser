require "erb"
require "net/http"
require "json"

RSpec.shared_context "rabbitMQ management" do
  let(:host) { ENV.fetch("RABBITMQ_HOST") }
  let(:url) do
    "http://#{host}:15672/api/definitions"
  end

  def get_definitions
    uri = URI(url)
    request = Net::HTTP::Get.new(uri)
    request.basic_auth("guest", "guest")
    response = Net::HTTP.start(uri.hostname, uri.port) do |http|
      http.request(request)
    end

    return JSON.parse(response.body, symbolize_names: true) if response.code == "200"

    {}
  end

  def force_close_connection(harmoniser_connection, timeout: 10, reason: "harmoniser spec forced close")
    bunny = harmoniser_connection.instance_variable_get(:@bunny)
    local = bunny.transport.local_address
    remote = bunny.transport.socket.remote_address
    name = "#{local.ip_address}:#{local.ip_port} -> #{remote.ip_address}:#{remote.ip_port}"
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout

    loop do
      code = delete_broker_connection(name, reason)
      return name if code == "204"

      if code != "404" || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        raise "Could not force close broker connection `#{name}`: last HTTP code #{code}"
      end

      sleep(0.1)
    end
  end

  def delete_broker_connection(name, reason)
    uri = URI("http://#{host}:15672/api/connections/#{ERB::Util.url_encode(name)}")
    request = Net::HTTP::Delete.new(uri)
    request.basic_auth("guest", "guest")
    request["X-Reason"] = reason
    Net::HTTP.start(uri.hostname, uri.port) { |http| http.request(request) }.code
  end
end
