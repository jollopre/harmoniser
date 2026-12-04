require "harmoniser/session_error_handler"

RSpec.describe Harmoniser::SessionErrorHandler do
  let(:error_handler) { instance_double(Harmoniser::ErrorHandler, handle_error: nil) }
  let(:exception) { Bunny::NetworkFailure.new("boom", RuntimeError.new("cause")) }
  let(:target) do
    Thread.new do
      Thread.current.report_on_exception = false
      sleep
    end
  end

  subject { described_class.new(error_handler: error_handler, thread: target) }

  after { reap(target) }

  def reap(thread)
    thread.kill.join(5)
  rescue Bunny::NetworkFailure
    nil
  end

  def wait_until_sleeping(thread)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    Thread.pass until thread.status == "sleep" || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
  end

  it "reports the exception to the error handler" do
    wait_until_sleeping(target)

    subject.raise(exception)

    expect(error_handler).to have_received(:handle_error)
      .with(exception, {description: "Connection is not recoverable"})
  end

  it "raises the exception in the target thread" do
    wait_until_sleeping(target)

    subject.raise(exception)

    expect { target.join(5) }.to raise_error(equal(exception))
  end

  it "reports before raising in the target thread" do
    wait_until_sleeping(target)
    order = []
    allow(error_handler).to receive(:handle_error) { order << [:reported, target.alive?] }

    subject.raise(exception)
    begin
      target.join(5)
    rescue Bunny::NetworkFailure
      order << :raised
    end

    expect(order).to eq([[:reported, true], :raised])
  end
end
