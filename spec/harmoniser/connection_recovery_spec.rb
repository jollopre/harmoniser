require "harmoniser/connection"
require "shared_context/connection_recovery"

RSpec.describe "Connection recovery after a broker forced close" do
  include_context "connection recovery"

  let(:connection) { Harmoniser::Connection.new(recoverable_connection_opts).tap(&:start) }

  after { connection.close }

  it "recovers and reopens existing channels" do
    channel = connection.create_channel

    force_close_connection(connection)
    seen = wait_for_recovery

    expect(seen.first).to eq(:started)
    expect(seen.last).to eq(:completed)
    expect(connection).to be_open
    expect(connection).not_to be_recovering_from_network_failure
    expect(channel).to be_open
  end
end
