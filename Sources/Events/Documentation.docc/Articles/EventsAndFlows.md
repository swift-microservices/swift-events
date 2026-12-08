# Events and flows

What an event carries as it travels, how related events are tied together, and what happens to
events at shutdown.

## Overview

The bus wraps every published ``Event`` in an ``EventEnvelope``. Transports only ever see the
envelope, so every transport moves the same bytes, and a handler receives the same facts in its
``EventContext``.

### The envelope

The envelope's fields follow the CloudEvents 1.0 attributes:

| Field | CloudEvents | |
| --- | --- | --- |
| ``EventEnvelope/id`` | `id` | Unique per event |
| ``EventEnvelope/name`` | `type` | The event's ``Event/eventName`` |
| ``EventEnvelope/source`` | `source` | The publishing service, from ``EventBusOptions/source`` |
| ``EventEnvelope/publishedAt`` | `time` | When the event was published |
| ``EventEnvelope/correlationId`` | `correlationid` | Shared by every event in one flow |
| ``EventEnvelope/causationId`` | `causationid` | The event whose handler published this one |
| ``EventEnvelope/partitionKey`` | `partitionkey` | Groups events that must stay in order |
| ``EventEnvelope/contentType`` | `datacontenttype` | `application/json` |

### Correlation and causation

An event published outside a handler starts a new flow: its correlation ID is its own ID, and it
has no cause. An event published from a handler, or from anything the handler calls, joins the
handled event's flow: it inherits that event's correlation ID and names it as its cause.

```swift
struct CreateInvoice: EventHandler {
    static let group = "billing.create-invoice"
    let events: any EventPublisher

    func handle(_ event: OrderPlaced, context: EventContext) async throws {
        // InvoiceCreated gets context.correlationId, and context.eventId as its cause.
        try await events.publish(InvoiceCreated(orderId: event.orderId))
    }
}
```

### Partition keys

Give events that must stay in order a partition key, such as the ID of the entity they're about.
Transports that partition, such as Kafka, use it to choose the partition:

```swift
struct OrderShipped: Event {
    static let eventName = "orders.order-shipped.v1"
    let orderId: UUID

    var partitionKey: String? { orderId.uuidString }
}
```

### Shutdown

On graceful shutdown the bus stops the transport's deliveries, then handles the ones it already
received before `run()` returns. A handler that publishes a follow-up event during that drain gets
``EventBusError/Code/stopped``, and the follow-up event is dropped. Catch the error if the handler
should still succeed:

```swift
do {
    try await events.publish(InvoiceCreated(orderId: event.orderId))
} catch let error as EventBusError where error.code == .stopped {
    Logger.current.warning("Shutting down; InvoiceCreated not published")
}
```

Cancelling the bus instead cancels running handlers and skips every event not yet handled. Their
deliveries aren't acknowledged, so a durable transport delivers them again.
