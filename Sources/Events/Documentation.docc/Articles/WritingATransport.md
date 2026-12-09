# Writing a transport

Carry events through a message broker, such as Kafka or Valkey, by conforming to
``EventTransport``.

## Overview

A transport moves ``EventEnvelope`` values between publishers and subscription groups. The
``EventBus`` owns everything else: encoding, handler lookup, concurrency, ordering, logging,
middleware and shutdown. A transport package usually wraps a broker client, writing envelopes as
broker messages and reading them back as ``EventDelivery`` values.

### The lifecycle

The bus calls a transport as follows:

1. ``EventTransport/register(_:)``, once per subscription, synchronously, before the bus runs.
   Record each subscription; create the broker's consumer groups later, when receiving starts.
2. ``EventTransport/withDeliveries(_:)``, once, for as long as the bus runs. Open the connections
   and consumers used for receiving, call the body with their deliveries, and close them after the
   body returns. The body returns once the bus has handled every delivery it took, and
   acknowledged each one shutdown didn't interrupt.
3. ``EventTransport/acknowledge(_:)``, after each delivery's handler finishes, including after
   ``EventTransport/stop()`` while the bus drains. Keep the path used for acknowledging open until
   the body returns.
4. ``EventTransport/stop()``, when the bus starts shutting down, which can be before
   ``EventTransport/withDeliveries(_:)`` calls its body.

``EventTransport/publish(_:)`` can be called at any time, from any task, including by handlers
while the bus drains. A transport whose broker client needs to run, such as a Kafka producer or a
Valkey client, leaves that to the application, which runs the client in its `ServiceGroup` ahead
of the bus, so the client outlives it.

### Receiving

The deliveries sequence yields an ``EventDelivery`` for each message, with the subscription group
it's for and a ``EventDelivery/receipt``: whatever the transport needs to acknowledge it, such as
a Kafka offset or a Valkey stream entry ID. Handlers never see the receipt.

Finish the sequence only after ``EventTransport/stop()``, once the deliveries already received
are delivered. Throw from it only when receiving itself fails, such as a lost connection: that
ends the bus's `run()`, and with it the service group. A single message that can't be read, such
as an invalid envelope, isn't a reason to stop the service: log it, acknowledge it, and skip it.

### Acknowledging

The bus acknowledges a delivery once its handler finishes, whether it succeeded or failed. It
doesn't acknowledge a delivery whose handler was interrupted by shutdown, so a durable transport
delivers that event again.

Several handlers run at once, so deliveries can be acknowledged out of order. A Kafka transport
commits a partition's offset only once every earlier offset in that partition is acknowledged.

### Stopping

``EventTransport/stop()`` ends receiving. It's called from a cancellation or shutdown handler,
synchronously and from any thread, so it must return quickly without blocking. It can be called
before ``EventTransport/withDeliveries(_:)`` calls its body, and more than once: on graceful
shutdown and again if the shutdown escalates to cancellation.

### Writing CloudEvents

Write envelopes in CloudEvents binary content mode, so other CloudEvents producers and consumers
can share your topics. ``EventEnvelope/cloudEventsHeaders(prefix:)`` gives a message's headers,
with the ``EventEnvelope/payload`` as its body, and
``EventEnvelope/init(cloudEventsHeaders:prefix:payload:)`` reads a message back, including one
from another producer:

```swift
// Publishing
let headers = envelope.cloudEventsHeaders(prefix: "ce_")

// Receiving
let envelope = try EventEnvelope(cloudEventsHeaders: headers, prefix: "ce_", payload: body)
```

Use the prefix of your protocol's CloudEvents binding: `ce_` for Kafka, `cloudEvents_` for AMQP,
and `ce-` for HTTP. Valkey and Redis streams have no binding; use `ce_`. A Kafka transport sends
the envelope's ``EventEnvelope/partitionKey``, when present, as the record key, so events with the
same key stay in one partition.

### Conforming

Spell the closure's isolation in ``EventTransport/withDeliveries(_:)`` as the protocol declares
it. A target that enables the `NonisolatedNonsendingByDefault` upcoming feature can leave it out:

```swift
public final class KafkaTransport: EventTransport {
    public typealias Receipt = KafkaOffset

    public func withDeliveries(
        _ body: nonisolated(nonsending) (Deliveries) async throws -> Void
    ) async throws {
        // Join the consumer groups, then hand the bus the deliveries.
    }
}
```
