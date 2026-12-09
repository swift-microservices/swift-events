# Getting started

Define an event, handle it, and run the bus in your service.

## Overview

This article walks through publishing an event from one module and handling it in another,
within a single service, using the in-process transport.

### Define an event

An event is a `Codable` value with a stable name. Put a version in the name, so the payload can
change shape later without breaking the services that read it:

```swift
import Events
import Foundation

struct OrderPlaced: Event {
    static let eventName = "orders.order-placed.v1"
    let orderId: UUID
}
```

### Handle the event

A handler names the event it handles and the subscription group it belongs to, and holds its
dependencies. Every group receives its own copy of every event:

```swift
struct CreateInvoice: EventHandler {
    static let group = "billing.create-invoice"
    let invoices: InvoiceService

    func handle(_ event: OrderPlaced, context: EventContext) async throws {
        try await invoices.create(for: event.orderId)
    }
}
```

For something small, subscribe a closure instead of declaring a type:

```swift
events.subscribe(to: OrderPlaced.self, group: "email.order-confirmation") { event, context in
    try await mailer.sendConfirmation(for: event.orderId)
}
```

### Create the bus and subscribe

Create the bus on a transport, and subscribe every handler before the bus starts running:

```swift
let events = EventBus(.memory)
events.subscribe(CreateInvoice(invoices: invoices))
```

To keep modules independent of the bus, pass them ``EventPublisher`` or ``EventSubscriber``
instead:

```swift
struct PlaceOrder {
    let events: any EventPublisher

    func callAsFunction(_ order: Order) async throws {
        try await orders.save(order)
        try await events.publish(OrderPlaced(orderId: order.id))
    }
}
```

Publish after your database transaction commits. Handlers run asynchronously, and could
otherwise act on data that's later rolled back.

### Run the bus

``EventBus`` is a service for swift-service-lifecycle. List it before the services that publish,
so they stop first and the bus handles what they published. Bind your logger with `withLogger`,
so the bus and its handlers log through it:

```swift
import Logging
import ServiceLifecycle

let logger = Logger(label: "orders")
try await withLogger(logger) { logger in
    let services = ServiceGroup(
        services: [events, app],
        gracefulShutdownSignals: [.sigterm],
        logger: logger
    )
    try await services.run()
}
```

Inside a handler, `Logger.current` carries the event's ID, correlation ID, name and group.

### Trace and measure

Add middleware when you create the bus. ``TracingEventMiddleware`` continues the publisher's
trace into every handler, and ``MetricsEventMiddleware`` counts and times what the bus does:

```swift
let events = EventBus(.memory) {
    TracingEventMiddleware()
    MetricsEventMiddleware()
}
```

### Test a handler

Call a handler directly with a context. Everything but the event name and group has a default:

```swift
@Test func createsAnInvoice() async throws {
    let invoices = MockInvoiceService()
    let context = EventContext(eventName: OrderPlaced.eventName, group: CreateInvoice.group)

    try await CreateInvoice(invoices: invoices).handle(OrderPlaced(orderId: id), context: context)

    #expect(await invoices.created == [id])
}
```
