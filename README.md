# Harmoniser

[![Gem Version](https://badge.fury.io/rb/harmoniser.svg)](https://badge.fury.io/rb/harmoniser)
![CI workflow](https://github.com/jollopre/harmoniser/actions/workflows/ci.yml/badge.svg)

Harmoniser is a minimalistic approach to interact with the RabbitMQ implementation of [AMQP 0-9-1](https://www.rabbitmq.com/amqp-0-9-1-reference.html) through [Bunny](https://github.com/ruby-amqp/bunny).

* Harmoniser provides a long-lived [connection](https://www.rabbitmq.com/connections.html) to RabbitMQ for efficient publishing and consuming of messages.
* Harmoniser issues a thread-safe dedicated [channel](https://www.rabbitmq.com/channels.html) for each publish/consume use case defined.
* Harmoniser offers a concise DSL to differentiate topology definition from other actions such as publishing or consuming.
* Harmoniser may run as a dedicated Ruby Process through its [CLI](https://github.com/jollopre/harmoniser/wiki/Harmoniser-CLI) as well as a part of other processes like Puma, Unicorn, Sidekiq, or similar.

## Getting Started

1. Add this line to your application's Gemfile:

```ruby
gem "harmoniser"
```

2. Install the gem:

```sh
  $ bundle install
```

On Ruby 3.2 and 3.3, the `openssl` gem required by Bunny is compiled from source, so the OpenSSL headers must be installed (e.g. `openssl-dev` on Alpine, `libssl-dev` on Debian).

3. Include `Harmoniser::Publisher` and/or `Harmoniser::Subscriber` in your classes. [This example](examples/routing/unicast.rb) declares a topology, a publisher and two subscribers in a single file.

4. Run Harmoniser CLI in order to process messages from your subscribers:

```sh
  $ bundle exec harmoniser --require ./a_path_to_your_ruby_file.rb
```

5. Inspect the logs to see if everything worked as expected. Look for logs containing `harmoniser@`.

## Concepts

Harmoniser is a library for publishing/consuming messages through RabbitMQ. It enables not only the connection of applications but also the scaling of an application by performing work in the background. This gem is comprised of three parts, and only one of them needs the Harmoniser process:

| Part | Where it runs | Needs the Harmoniser process? |
|---|---|---|
| Topology (exchanges, queues and bindings) | A one-off step such as a deploy or rake task | No |
| Publisher | Any Ruby process (puma, unicorn, passenger, sidekiq, a console, etc) | No |
| Subscriber | The [Harmoniser Server](#harmoniser-server) | Yes |

[examples/separate_processes](examples/separate_processes) shows each part running on its own, which is the recommended shape. [examples/single_process](examples/single_process/ping_pong.rb) shows all of them inside the Harmoniser process, including subscribers that publish.

### Publisher

The Publisher runs in any Ruby process (puma, unicorn, passenger, sidekiq, etc) and enables you to push messages through a [RabbitMQ Exchange](https://www.rabbitmq.com/tutorials/amqp-concepts.html#exchanges). Creating a publisher is as simple as:

```ruby
require "harmoniser"

class PaymentsPublisher
  include Harmoniser::Publisher
  harmoniser_publisher exchange_name: "payments"
end

PaymentsPublisher.publish({ amount: 100 }.to_json, routing_key: "payment.succeeded")
```

The code above assumes that the exchange is already defined. We would like to emphasize that defining RabbitMQ topology (exchanges, queues and bindings) should be performed outside of the class whose role is purely focused on publishing. For more details on how to define the topology, refer to [this example](examples/separate_processes/topology.rb).

### RabbitMQ

RabbitMQ is the message broker used to publish/consume messages through Harmoniser. It can be configured using `Harmoniser.configure` as follows:

```ruby
require "harmoniser"

Harmoniser.configure do |config|
  config.connection_opts = {
    host: "rabbitmq"
  }
end
```

The options permitted for `connection_opts` are those accepted by [Bunny](https://github.com/ruby-amqp/bunny/blob/main/docs/guides/connecting.md#using-a-map-of-parameters) since Harmoniser is built on top of the widely used Ruby client for RabbitMQ.

`connection_opts` is a Hash. If you build it from an `amqps://` URI (for instance with `AMQ::Settings.parse_amqp_url`), peer verification stays enabled unless the URI sets `?verify=`, so brokers using a private CA need `?cacertfile=`. Credentials and vhost in the URI are percent-decoded, so encode a space as `%20` rather than `+`.

### Harmoniser Server

Harmoniser server is a process specifically dedicated to running Subscribers that listen to [Rabbit Queues](https://www.rabbitmq.com/tutorials/amqp-concepts.html#queues). Like any other Ruby process (puma, unicorn, passenger, sidekiq, etc), Harmoniser remains up and running unless OS Signals such as SIGINT or SIGTERM  are sent to it. During boot time, the server can register each class from your code that includes `Harmoniser::Subscriber` module. Creating a subscriber is as simple as:

```ruby
class LedgerSubscriber
  include Harmoniser::Subscriber
  harmoniser_subscriber queue_name: "ledger.payment_succeeded"

  def self.on_delivery(delivery_info, properties, payload)
    puts "ledger.payment_succeeded received: #{payload}"
  end
end
```

The code above assumes that the queue and its binding to an exchange are already defined. You can find more details about how this is specified [here](examples/separate_processes/topology.rb).

A subscriber can publish too: include `Harmoniser::Publisher` in the same class, as [this example](examples/single_process/ping_pong.rb) does.

To enable subscribers to receive messages from a queue, you should spin up a dedicated Ruby process as follows:

```sh
  $ bundle exec harmoniser --require ./a_path_to_your_ruby_file.rb
```

The process exits with:

* `0` after SIGINT or SIGTERM, once subscribers are stopped.
* `138` after SIGUSR1, once subscribers are stopped. Harmoniser sends it to itself when RabbitMQ closes a channel because a message was not acknowledged within the consumer timeout.
* `1` when the connection to RabbitMQ fails in a way that cannot be recovered. The error is passed to the `on_error` handlers first.

Run it under a supervisor (systemd, Kubernetes, etc.) that restarts it on a non-zero exit.

For more information about the various options accepted by the Harmoniser process, refer to the [Harmoniser CLI documentation](https://github.com/jollopre/harmoniser/wiki/Harmoniser-CLI).

## Examples

Every runnable example states the command to run it and the output to expect at the top of the file. The commands are meant for a checkout of this repository with its docker compose services up (`make up`), which is why they call `bin/harmoniser` directly.

| Example | What it shows |
|---|---|
| [separate_processes](examples/separate_processes) | Topology, publisher and subscriber each in its own process. The recommended shape |
| [single_process/ping_pong.rb](examples/single_process/ping_pong.rb) | Topology and two subscribers that publish to each other, all inside the Harmoniser process |
| [resilience](examples/resilience) | A long-lived publisher and a manual-ack subscriber that keep working across a connection loss. A publish made while the publisher's connection is recovering raises; every other message is processed |
| [routing/unicast.rb](examples/routing/unicast.rb) | A direct exchange: each message reaches exactly one queue |
| [routing/multicast.rb](examples/routing/multicast.rb) | A topic exchange: a message reaches every queue whose binding matches |
| [routing/broadcast.rb](examples/routing/broadcast.rb) | A fanout exchange: a message reaches every queue |
| [routing/unroutable.rb](examples/routing/unroutable.rb) | What happens to a message that no queue is bound to receive |
| [testing](examples/testing) | Asserting on publications and topology in mock mode, without RabbitMQ |
| [rails](examples/rails) | The files to add to a Rails application |

The `routing` and `single_process` examples declare their exchanges and queues as auto-delete so nothing is left in RabbitMQ once they stop. Use durable exchanges and queues in production, as `separate_processes` does: an auto-delete queue disappears whenever its last consumer goes away, including during a connection recovery.

### Rails

[examples/rails](examples/rails) is not a runnable application. It contains the four files to add to an existing one:

* `config/initializers/harmoniser.rb` configures the connection.
* `lib/tasks/harmoniser.rake` declares the topology. Run it once, for instance at deploy time, with `bin/rails harmoniser:topology`.
* `app/publishers/charges_publisher.rb` is called from your web or job processes.
* `app/subscribers/charge_succeeded_subscriber.rb` is run by the Harmoniser process, started from the application root with `bundle exec harmoniser --require .`

Subscribers are registered when their class is loaded, so the Harmoniser process must run with eager loading enabled, which is the Rails default in production.

## Contributing

If you are facing issues that you suspect are related to Harmoniser, please consider opening an issue [here](https://github.com/jollopre/harmoniser/issues). Remember to include as much information as possible such as version of Ruby, Rails, Harmoniser, OS, etc.

If you believe you have encountered a potential bug, providing detailed information about how to reproduce it can greatly expedite the fix.

### Code

To contribute to this codebase, you will need to setup your local development using the following steps:

```sh
# Prepare the environment for working locally.
  $ make build
# Perform the desired changes into your local copy
  $ make test
```

You can also access the running container by executing `$ make shell` and then execute any commands related to Harmoniser within its isolated environment.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Author

Jose Lloret, [<jollopre@gmail.com>](mailto:jollopre@gmail.com)
