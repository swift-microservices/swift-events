# Events and flows

Understand what an event carries, how related events stay together, and what happens to events
when your service stops.

## Overview

The bus wraps every published ``Event`` in an ``EventEnvelope``. Transports only see envelopes,
and a handler receives the envelope's facts in its ``EventContext``, so a handler behaves the same
whichever transport carried its event.

### The envelope

An envelope's fields follow the CloudEvents 1.0 attributes, so services written in other
languages can read your events:

| Field | CloudEvents attribute | Description |
| --- | --- | --- |
| ``EventEnvelope/id`` | `id` | Unique per event |
| ``EventEnvelope/name`` | `type` | The event's ``Event/eventName`` |
| ``EventEnvelope/source`` | `source` | The publishing service, from ``EventBusOptions/source`` |
| ``EventEnvelope/publishedAt`` | `time` | When the event was published |
| ``EventEnvelope/correlationId`` | `correlationid` | Shared by every event in one flow |
| ``EventEnvelope/causationId`` | `causationid` | The event whose handler published this one |
| ``EventEnvelope/partitionKey`` | `partitionkey` | Keeps related events in order |
| ``EventEnvelope/contentType`` | `datacontenttype` | `application/json` |

The payload is the event encoded as JSON, with keys in sorted order and dates as RFC 3339 text,
such as `2026-12-09T02:06:28.250Z`. Dates keep millisecond precision, so a handler may receive a
`Date` slightly earlier than the one published.

### Flows

An event published outside a handler starts a new flow: its correlation ID is its own ID, and it
has no cause. An event published from a handler, or from anything the handler calls, joins the
handled event's flow. It inherits that event's correlation ID and names it as its cause, so you
can trace a business process across services by its correlation ID.

```swift
struct CreateInvoice: EventHandler {
    static let group = "billing.create-invoice"
    let events: any EventPublisher

    func handle(_ event: OrderPlaced, context: EventContext) async throws {
        // InvoiceCreated joins the order's flow, with this event as its cause.
        try await events.publish(InvoiceCreated(orderId: event.orderId))
    }
}
```

### Ordering

The bus runs up to ``EventBusOptions/maxConcurrentHandlers`` handlers at once, so by default
unrelated events are handled in parallel. Give events that must stay in order a partition key,
such as the ID of the entity they're about:

```swift
struct OrderShipped: Event {
    static let eventName = "orders.order-shipped.v1"
    let orderId: UUID

    var partitionKey: String? { orderId.uuidString }
}
```

Each subscription group then handles events with the same key one at a time, in the order the
transport delivers them. A partitioning transport, such as one for Kafka, also keeps them in the
same partition.

### Delivery guarantees

A handler that throws doesn't stop the bus: the error is logged, and the delivery is acknowledged
all the same. The bus doesn't retry, so handle errors you can recover from inside the handler.

What happens when your service stops depends on the transport. ``MemoryTransport`` keeps events
in memory only, so events not yet handled when the process exits are lost. A durable transport
delivers again any event whose handler didn't finish, so a handler may see the same event more
than once. Make handlers idempotent, for example by recording the ``EventContext/eventId`` of
events already handled.

### Shutdown

On graceful shutdown, the bus stops the transport receiving events, then handles the deliveries
it already took. Cancelling the bus instead cancels running handlers and handles nothing more;
their deliveries aren't acknowledged, so a durable transport delivers them again.

With ``MemoryTransport``, publishing fails with ``EventBusError/Code/stopped`` once the bus
starts shutting down, since no handler would run for the event. A handler that publishes a
follow-up event during the drain gets that error. If the handler lets it escape, its delivery is
left unacknowledged, as if shutdown had interrupted it.
