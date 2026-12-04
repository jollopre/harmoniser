# Changelog

## [0.16.0] - 2026-12-04

### Changed
- Update Bunny from 2.24 to 3.6 (and amq-protocol to 2.10). Bunny now depends on the `openssl` gem >= 3.3. Ruby 3.2 and 3.3 ship an older version, so the gem is compiled from source and the build environment needs the OpenSSL headers (e.g. `openssl-dev` on Alpine, `libssl-dev` on Debian)
- Harmoniser server exits with status 1 when the connection to RabbitMQ fails in a way Bunny cannot recover from. The error is first passed to the `on_error` handlers with the description `Connection is not recoverable`. Bunny 3 keeps these errors instead of raising them, which would leave the server running without consuming. Outside the server, Bunny's default is kept
- Channels are not `open?` while their connection is recovering. Stopping Harmoniser during a recovery therefore skips cancelling consumers and closing channels, and the broker releases them when the connection closes. The stop still waits for the recovery to finish, as it did with Bunny 2.24, so a process stopped while RabbitMQ is unreachable does not exit until the broker is back or its supervisor kills it
- Publishing while the connection is down raises `Bunny::ChannelAlreadyClosed` instead of `Bunny::ConnectionClosedError`. Both inherit from `Bunny::Exception`
- `publish` keeps `:routing_key` in the options hash given by the caller instead of removing it. The debug log line after a publish now shows the routing key, and reusing the same options hash routes every message
- Bunny logs "Retrying connection on next host in line" and network errors during recovery at DEBUG instead of WARN. Alerts based on those messages stop firing. Harmoniser's "Recovery attempt started" and "Recovery completed" logs remain at INFO
- TLS 1.3 can be negotiated (TLS 1.2 was the only version before). Use `tls_min_version` and `tls_max_version` in `connection_opts` to restrict it. `connection_timeout` now also limits the TLS handshake
- Remove `verify_peer: false` from the default `connection_opts`, so TLS connections verify the broker certificate and its hostname unless `verify_peer: false` is set explicitly. Brokers using a private CA need `tls_ca_certificates`, and `host` must match a name in the certificate. Connections without TLS are not affected
- When `connection_opts` are built from an `amqps://` URI, peer verification is no longer disabled if `?verify=` is missing, so brokers using a private CA need `?cacertfile=`. Credentials and vhost in a URI are percent-decoded, so `+` no longer means a space
- Reorganise the examples by purpose into `examples/separate_processes`, `examples/single_process`, `examples/routing`, `examples/resilience`, `examples/testing` and `examples/rails`. Each runnable example states how to run it and the output to expect

### Removed
- Remove `examples/bunny` and the `examples/payments` Rails application, together with its docker compose services

## [0.15.0] - 2026-03-03

### Changed
- Close all channels tracked by `Harmoniser::Connection` before closing the connection. This ensures consumers are cancelled and channels are closed while the connection is still open, preventing `Bunny::ConnectionClosedError` that could occur when a consumer acknowledges a message concurrently during shutdown
- Introduce `Harmoniser::Channel#close` and `Harmoniser::Channel#open?` to expose channel lifecycle as part of the public interface
- Inject logger into `Harmoniser::Channel` for consistent logger usage across the codebase

## [0.14.0] - 2025-11-25

### Added
- Introduce Mock functionality for testing without RabbitMQ dependency. Usage:

```ruby
require "harmoniser/mock"
Harmoniser::Mock.mock!

# Your Publisher/Subscriber code works the same but without RabbitMQ
class TestPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "my_exchange"
end

exchange = TestPublisher.publish("message", routing_key: "test")
published_messages = exchange.published_messages # Access captured messages
```

- Add examples for mock publishing and topology under `examples/` folder
- Create Channel wrapper (`Harmoniser::Channel`) to isolate RabbitMQ dependencies

### Changed
- Remove explicit dependencies to Bunny classes except for Consumer, enabling better RabbitMQ isolation through a single, well-defined interface
- Use Channel wrapper everywhere except for subscriptions (which still require actual Channel instance for Bunny::Consumer)


## [0.13.0] - 2025-05-19

### Added
- Introduce Harmoniser.configuration#on_error callback to handle errors that occur while running the application, (e.g. when a subscriber raises an error, or when a connection cannot be established to RabbitMQ). This method permits appending as many handlers as needed. Usage:

```ruby
Harmoniser.configuration do |config|
  config.on_error do |error, ctx|
    # error is the exception, i.e. StandardError class raised by the application whereas ctx is the context of the error passed as Hash. The ctx hash contains at least the key `description` which is a string describing the error.

    puts "An error occurred: exception = `#{error.detailed_message}`; description = `#{ctx[:description]}`"
  end
end
```

### Changed
- Update Bunny to the latest version, i.e., 2.24
- Delegate into Bunny::Channel to cancel consumers and close channel through
Channel#cancel_consumers_before_closing!
- Change severity level from error to warning for errors occurring at channel level


## [0.12.0] - 2024-12-22

### Changed
- Perform retries connecting to RabbitMQ only if Harmoniser runs as the main process
- Change from IO.pipe to Thread::Queue so that an OS signal is exchanged through a queue safely.

## [0.11.0] - 2024-10-09

### Added
- Attach callbacks for block/unblock at Connection
- Introduce Connectable to accommodate Session/Channel management
- Attach at_exit hook for maybe closing Publisher connection. Only applicable for cases in which harmoniser is not the process running.

### Changed
- Separate connection for Publisher, Subscriber and Topology as per recommendations from [RabbitMQ official docs](https://www.rabbitmq.com/docs/alarms#effects-on-clusters)

## [0.10.0] - 2024-09-16

### Added
- Add a concurrency option to the CLI. By default, concurrency is unbounded, i.e., each subscriber
  has its own thread dedicated to processing messages
- Introduce Harmoniser::Subscriber::Registry for holding references to classes that include
  Harmoniser::Subscriber
- Kill the process when an ACK timeout is received through any channel. The process terminates with
  exit code 138
- Add a 25-second timeout to shut down the process. This is only applicable to processes using the
  concurrency option

### Changed
- Update Bunny to the latest version, i.e., 2.23
- Cancel subscribers and connection is done within the Launcher context instead of relying on
  at_exit hook
- Prevent the connection from being closed after Topology#declare finishes; only the channel used
  is closed

## [0.9.0] - 2024-08-09

### Added
- Add debug log when a message is received by a subscriber
- Add error_class, error_message and error_backtrace for `--require` option from cli

### Changed
- Amend debug log when a message is published so that exchange name is included
- Improve error message for MissingExchangeDefinition and
  MissingConsumerDefinition
- Define dev dependencies through Gemfile instead of gemspec
- Changed Topology methods to return self so that Topology definition becomes chainable

## [0.8.1] - 2024-04-08

### Fixed
- Exit ruby process when harmoniser is not the main process. More details at [issue](https://github.com/jollopre/harmoniser/issues/41).

## [0.8.0] - 2024-03-31

### Added
- Implement retry mechanism to establish connection to RabbitMQ. More details at [issue](https://github.com/jollopre/harmoniser/issues/39).
- Strengthen at_exit hook to not break when connection cannot be closed.

## [0.7.0] - 2024-01-03

### Added
- Add a default on_return callback for Publisher. When a message marked as mandatory is published and cannot be routed to any queue, a detailed log is output.

### Changed
- Improve README to highlight Harmoniser golden features
- Shorten the gemspec summary

### Removed
- Delete docs folder since github wiki is the way to document the library.
- Delete .travis.yml since we no longer use for CI/CD integration.

## [0.6.0] - 2023-12-30

### Added
- Create a channel for each class including Harmoniser::Publisher or Harmoniser::Subscriber. A mutex in the context of the class including Publisher or Subscriber modules control access to the resources created as well as guarantees safe publication under multi-thread process.
- Introduce broadcast and unicast examples.
- Amend specs to wipe out RabbitMQ resources created during spec execution.

### Changed
- Honour verbose option regardless of the environment configuration set. For instance, for non-production environment, verbose is no longer verbose set by default.

## [0.5.0] - 2023-12-20

### Added
- Setup at_exit hook to be executed when Harmoniser exits for an opened RabbitMQ connection
- Add defaults to Bunny::Session for timeouts and recovery attempts
- Fix boot up problems for payments application example
- Perform refactoring of internals such as slimming down Configuration

## [0.4.0] - 2023-12-07

### Added
- Default logger with error severity for when errors occur at channel level
- Default logger with error severity for when errors occur while processing a message from a queue

### Removed
- Unused docker image for rabbitMQ (only for development purposes)

## [0.3.0] - 2023-11-29

### Added

- Introduce github action for building, linting and running specs anytime a pull request is opened or push to master happens

## [0.2.0] - 2023-11-28

### Added

- Introduce github action for releasing the gem once is merged into master

## [0.1.0] - 2023-11-27

### Added

- Support to express publishing through any kind of exchanges
- Capability to subscribe to queues
- Express RabbitMQ topology separated from the responsibility of publishing or subscribing
- Provide dedicated Ruby process to consume messages through the subscribers defined
