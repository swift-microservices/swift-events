# Swift Events

[![Documentation](https://img.shields.io/badge/docc-read_documentation-blue)](https://swiftpackageindex.com/swift-microservices/swift-events/documentation)
[![Release](https://img.shields.io/github/v/release/swift-microservices/swift-events)](https://github.com/swift-microservices/swift-events/releases)
[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fswift-microservices%2Fswift-events%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/swift-microservices/swift-events)
[![CI](https://github.com/swift-microservices/swift-events/actions/workflows/main.yml/badge.svg?branch=main)](https://github.com/swift-microservices/swift-events/actions/workflows/main.yml)

Swift Events is an event bus for Swift services. A module publishes an event without knowing who
handles it, and other modules react to it, in process or through a broker.

- 📨 Typed events and handlers, each handler its own subscription group
- ☁️ CloudEvents 1.0 envelopes, with correlation and causation filled in for you
- 🔭 Tracing and metrics as opt-in middleware, logging through swift-log's task-local logger
- 🐧 Supports Linux (including the static SDK) and macOS 15+
- 🔧 Built with Swift 6.3+ in Swift 6 language mode

🔗 Jump to:
- 📖 [Overview](#-overview)
- 🏁 [Getting Started](#-getting-started)
- 📘 [Documentation](#-documentation)
- 🧰 [Release Info](#-release-info)
- 🛠️ [Support](#%EF%B8%8F-support)

## 📖 Overview

An `EventBus` publishes `Event` values and runs the handlers subscribed to them. Every
subscription has a **group**, and each group receives its own copy of every event, so billing and
email can both react to the same `OrderPlaced`. The bus is a `Service` for swift-service-lifecycle:
it runs a bounded number of handlers at once and drains the events it has on graceful shutdown.

Events move through a transport. The built-in `.memory` transport keeps them in process, for the
modules of a modular monolith; a broker transport carries them between services. Either way, an
event travels in a CloudEvents 1.0 envelope, so other CloudEvents producers and consumers can
share a broker's topics.

**Key Features:**
- 🧩 **Module boundaries**: a module depends on `EventPublisher` or `EventSubscriber`, never on the
  bus or its transport.
- 🔗 **Flows**: an event published while handling another joins its flow, with the same
  correlation ID and the handled event as its cause.
- 🚦 **Bounded concurrency, kept in order**: at most `maxConcurrentHandlers` handlers run at
  once, and each group handles events with the same partition key one at a time, in order.
- 🔌 **Middleware**: wrap every publish and every handled delivery to add tracing, metrics or your
  own headers.
- 🧪 **Easy to test**: call a handler directly with an `EventContext`, no bus needed.

### Rules to know

- **Subscribe before the bus runs.** Subscribing after it starts, or subscribing the same event
  and group twice, is a programmer error and crashes.
- **Keep event names and groups stable.** An event's `eventName` is its identity on the wire, so
  put a version in it, such as `orders.order-placed.v1`. A group's name identifies its position in
  a broker's stream.
- **Publish after your transaction commits.** Handlers run asynchronously and may otherwise see
  uncommitted state.
- **A failing handler is logged, not retried,** and its delivery is acknowledged all the same.
- **Make handlers idempotent.** A durable transport delivers again any event whose handler didn't
  finish, so a handler may see an event more than once; `context.eventId` identifies it. The
  `.memory` transport keeps nothing across a restart.

## 🏁 Getting Started

### Prerequisites

- Swift version: Swift 6.3+
- Platforms: macOS 15+ or Linux

To install or upgrade Swift, see https://www.swift.org/install/

### Adding as a dependency

Add the package to your `Package.swift`, and the `Events` product to your targets. Until 1.0.0,
a minor version may break the API, so allow patch updates only:

```swift
dependencies: [
    .package(url: "https://github.com/swift-microservices/swift-events.git", .upToNextMinor(from: "0.1.0"))
],
targets: [
    .target(
        name: "Billing",
        dependencies: [
            .product(name: "Events", package: "swift-events")
        ]
    )
]
```

Running the bus in a `ServiceGroup` also uses
[swift-service-lifecycle](https://github.com/swift-server/swift-service-lifecycle) and
[swift-log](https://github.com/apple/swift-log), which your executable target depends on directly.

### Usage

#### Publishing and handling an event

An event is a `Codable` value with a stable name. A handler names the event it handles and its
group, and holds its dependencies:

```swift
import Events
import Foundation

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

try await events.publish(OrderPlaced(orderId: id))
```

For something small, subscribe a closure instead:

```swift
events.subscribe(to: OrderPlaced.self, group: "email.order-confirmation") { event, context in
    try await mailer.sendConfirmation(for: event.orderId)
}
```

#### Running the bus

`EventBus` is a `Service`. List it before the application, so the application stops first and the
bus drains what's left, and bind your logger with `withLogger`, so the bus and its handlers log
through it:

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

Inside a handler, `Logger.current` carries `event.id`, `event.correlation_id`, `event.name` and
`event.group`.

#### Across modules

A module takes the narrowest protocol it needs:

```swift
// Orders
struct PlaceOrder {
    let events: any EventPublisher
}

// Billing
enum BillingModule {
    static func subscribe(on events: some EventSubscriber, invoices: InvoiceService) {
        events.subscribe(CreateInvoice(invoices: invoices))
    }
}
```

#### Tracing and metrics

Add middleware when creating the bus. The first one listed is the outermost:

```swift
let events = EventBus(.memory) {
    TracingEventMiddleware()
    MetricsEventMiddleware()
}
```

`TracingEventMiddleware` traces publishing in a `send` span and handling in a `process` span that
continues the publisher's trace, with OpenTelemetry's messaging attributes.
`MetricsEventMiddleware` records `events.published`, `events.handled` by outcome, and
`events.handler.duration`. Write your own by conforming to `EventMiddleware`.

#### Testing a handler

Call it directly with a context; everything but the event name and group has a default:

```swift
@Test func createsAnInvoice() async throws {
    let invoices = MockInvoiceService()
    let context = EventContext(eventName: OrderPlaced.eventName, group: CreateInvoice.group)

    try await CreateInvoice(invoices: invoices).handle(OrderPlaced(orderId: id), context: context)

    #expect(await invoices.created == [id])
}
```

### Options

| Option | Default | |
| --- | --- | --- |
| `maxConcurrentHandlers` | `16` | Handlers running at the same time. `1` handles every event in order. |
| `source` | process name | Identifies this service in each event's `source`, such as `/orders-service`. |

```swift
let events = EventBus(.memory, options: EventBusOptions(maxConcurrentHandlers: 32, source: "/orders-service"))
```

## 📘 Documentation

- [API Documentation](https://swiftpackageindex.com/swift-microservices/swift-events/documentation)
  - the full reference on Swift Package Index
- [Getting started](https://swiftpackageindex.com/swift-microservices/swift-events/documentation/events/gettingstarted)
  - define an event, handle it, and run the bus in your service
- [Events and flows](https://swiftpackageindex.com/swift-microservices/swift-events/documentation/events/eventsandflows)
  - what an event carries, flows, ordering, delivery guarantees and shutdown
- [Writing a transport](https://swiftpackageindex.com/swift-microservices/swift-events/documentation/events/writingatransport)
  - what a transport implements, and how it maps envelopes onto a broker's messages

Transports:

| Transport | Package |
| --- | --- |
| `.memory` | Built in: in process, up to 10,000 buffered events by default |

## 🧰 Release Info

- Versioning: [Semantic Versioning](https://semver.org). Before 1.0.0, a minor version may break
  the public API; from 1.0.0, only a new major version does, and CI checks every pull request for
  API breakage.
- Release notes: [GitHub Releases](https://github.com/swift-microservices/swift-events/releases)
- Version compatibility: CI tests every supported Swift release from 6.3 up (plus nightly
  toolchains) on Linux x86_64 and aarch64, and builds with the static Linux SDK.

## 🛠️ Support

If you have a question or found a problem, please
[open an issue](https://github.com/swift-microservices/swift-events/issues).

Pull requests are welcome. Keep a change focused, prove new behaviour with a test, and label the
pull request with its semantic version impact.

### Development

```sh
swift test
swift-format lint --strict --recursive Package.swift Sources Tests    # what the soundness check runs
```

## License

MIT. See [LICENSE](LICENSE).
