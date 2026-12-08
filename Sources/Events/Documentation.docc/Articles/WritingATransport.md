# Writing a transport

What a transport implements, and how it maps envelopes onto a broker's messages.

## Overview

A transport moves ``EventEnvelope`` values between publishers and subscription groups. The
``EventBus`` owns everything else: encoding, handler lookup, concurrency, logging, middleware and
shutdown.

### The protocol

The bus calls an ``EventTransport`` in this order:

1. ``EventTransport/registerSubscription(_:)``, once per subscription, before the bus runs.
2. ``EventTransport/withDeliveries(_:)``, once, for as long as the bus runs. Open the connections
   and consumers used for receiving inside it, and close them before it returns.
3. ``EventTransport/acknowledge(_:)``, after each delivery's handler finished, whether it
   succeeded or failed. Deliveries whose handler was cancelled aren't acknowledged, so a durable
   transport delivers them again. With more than one concurrent handler, deliveries can be
   acknowledged out of order.
4. ``EventTransport/stop()``, on shutdown: end the deliveries after the ones already received.

``EventTransport/publish(_:)`` can be called at any time, from any task.

Each ``EventDelivery`` carries a transport-defined ``EventDelivery/receipt``, such as a Kafka
offset or a Valkey stream entry ID, for acknowledging it. Handlers never see it.

### CloudEvents on the wire

A broker transport writes envelopes in CloudEvents binary content mode, so other CloudEvents
producers and consumers can share its topics. ``EventEnvelope/cloudEventsHeaders(prefix:)`` gives
the message's headers, with the ``EventEnvelope/payload`` as its body, and
``EventEnvelope/init(cloudEventsHeaders:prefix:payload:)`` reads a message back, including one
from another producer:

```swift
// Publishing
let headers = envelope.cloudEventsHeaders(prefix: "ce_")
try await producer.send(key: envelope.partitionKey, headers: headers, value: envelope.payload)

// Receiving
let envelope = try EventEnvelope(cloudEventsHeaders: message.headers, prefix: "ce_", payload: message.value)
```

Use the `ce_` prefix for Kafka and AMQP, and `ce-` for HTTP. A Kafka transport should also use the
partition key, when present, as the record key, so events with the same key land in the same
partition.

### The in-memory transport

``MemoryTransport`` buffers up to 10,000 events by default; use
``EventTransport/memory(capacity:)`` to change that. Publishing to a full buffer throws
``EventBusError/Code/bufferFull`` instead of waiting, so a handler that publishes can never
deadlock the bus. One buffered event counts once however many groups receive it, and events
without subscribers take no space.
