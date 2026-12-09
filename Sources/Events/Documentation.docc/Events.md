# ``Events``

Publish events in one module and handle them in others, in process or through a message broker.

## Overview

Events decouple the parts of a service. A module publishes an ``Event`` without knowing who
reacts to it, and other modules subscribe handlers. Each handler belongs to a subscription group,
and every group receives its own copy of every event, so billing and email can both react when an
order is placed.

An ``EventBus`` runs as a service alongside the rest of your application. It handles a bounded
number of events at once, keeps related events in order, and finishes its work when the
application shuts down. Events travel through an ``EventTransport``: ``MemoryTransport`` keeps
them in process, and a broker transport carries them between services.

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

let events = EventBus(.memory)
events.subscribe(CreateInvoice(invoices: invoices))

let services = ServiceGroup(services: [events, app], gracefulShutdownSignals: [.sigterm], logger: logger)
try await services.run()
```

Every event travels in an ``EventEnvelope`` that follows the CloudEvents specification, so
services written in other languages can read it. When a handler publishes an event, the bus
records which event caused it, so you can follow a flow of events across your system.

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:EventsAndFlows>
- ``EventBus``
- ``Event``
- ``EventHandler``

### Handling events

- ``EventContext``
- ``EventID``
- ``EventBusOptions``
- ``EventBusError``

### Module boundaries

- ``EventPublisher``
- ``EventSubscriber``

### Middleware

- ``EventMiddleware``
- ``TracingEventMiddleware``
- ``MetricsEventMiddleware``

### Transports

- <doc:WritingATransport>
- ``EventTransport``
- ``MemoryTransport``
- ``EventEnvelope``
- ``EventDelivery``
- ``EventSubscription``

### Supporting types

- ``EventMiddlewareBuilder``
- ``PassthroughEventMiddleware``
- ``ConditionalEventMiddleware``
