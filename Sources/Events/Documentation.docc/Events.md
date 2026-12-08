# ``Events``

Publish events and handle them in other modules, in process or through a broker.

## Overview

`Events` is an event bus for Swift services. A module publishes an ``Event`` without knowing who
handles it, and other modules subscribe handlers to it, each as its own subscription group that
receives its own copy.

The bus runs as a `Service` under swift-service-lifecycle: it limits how many handlers run at
once, drains on graceful shutdown, and logs through the task-local `Logger.current`. Middleware
wraps every publish and every handled delivery, and adds tracing and metrics when you ask for
them. Events move through an ``EventTransport``: ``MemoryTransport`` within one process, or a
broker transport between services.

Every event travels in an ``EventEnvelope`` whose fields follow the CloudEvents 1.0 attributes,
including a correlation ID shared by every event in one flow and the ID of the event that caused
it, which the bus fills in for events published while handling another.

### Example

```swift
struct OrderPlaced: Event {
    static let eventName = "orders.order-placed.v1"
    let orderId: UUID
}

struct CreateInvoice: EventHandler {
    static let group = "billing.create-invoice"
    let invoices: InvoiceService

    func handle(_ event: OrderPlaced, context: EventContext) async throws {
        try await invoices.create(for: event.orderId)
    }
}

let events = EventBus(.memory) {
    TracingEventMiddleware()
    MetricsEventMiddleware()
}
events.subscribe(CreateInvoice(invoices: invoices))

try await events.publish(OrderPlaced(orderId: id))
```

## Topics

### Essentials

- <doc:EventsAndFlows>
- <doc:WritingATransport>

### The bus

- ``EventBus``
- ``EventBusOptions``
- ``EventBusError``

### Events and handlers

- ``Event``
- ``EventHandler``
- ``EventContext``
- ``EventID``

### Module boundaries

- ``EventPublisher``
- ``EventSubscriber``

### Middleware

- ``EventMiddleware``
- ``EventMiddlewareBuilder``
- ``TracingEventMiddleware``
- ``MetricsEventMiddleware``
- ``PassthroughEventMiddleware``
- ``ConditionalEventMiddleware``

### Transports

- ``EventTransport``
- ``MemoryTransport``
- ``EventEnvelope``
- ``EventDelivery``
- ``EventSubscriptionKey``
