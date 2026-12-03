# Swift Events

[![Documentation](https://img.shields.io/badge/docc-read_documentation-blue)](https://swiftpackageindex.com/swift-microservices/swift-events/documentation)
[![Release](https://img.shields.io/github/v/release/swift-microservices/swift-events)](https://github.com/swift-microservices/swift-events/releases)
[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fswift-microservices%2Fswift-events%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/swift-microservices/swift-events)
[![CI](https://github.com/swift-microservices/swift-events/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/swift-microservices/swift-events/actions/workflows/ci.yml)

Swift Events publishes one topic's events and hands them to your handlers. Your modules publish
and react to events without ever importing a broker's client.

- 📦 Two protocols and an event, with no dependencies
- 🧩 An in-process publisher for modular monoliths and for tests, with no broker
- 🔌 Brokers ship as separate packages:
  [swift-events-kafka](https://github.com/swift-microservices/swift-events-kafka) and
  [swift-events-valkey](https://github.com/swift-microservices/swift-events-valkey)
- 🐧 Supports Linux and macOS 15+
- 🔧 Built with Swift 6.3+ in Swift 6 language mode

🔗 Jump to:
- 📖 [Overview](#-overview)
- 🏁 [Getting Started](#-getting-started)
- 📘 [Documentation](#-documentation)
- 🧰 [Release Info](#-release-info)
- 🛠️ [Support](#%EF%B8%8F-support)

## 📖 Overview

An application sees two protocols. A use case publishes batches of events to one topic through
`any EventPublisher`, and an `EventHandler` is what you write to react to them. An event is a key
and a payload of bytes: the library orders by the key and never reads the payload.

```swift
public struct Event: Sendable, Hashable {
    public var key: [UInt8]
    public var value: [UInt8]
}

public protocol EventPublisher: Sendable {
    func publish(_ events: [Event]) async throws
}

public protocol EventHandler: Sendable {
    func handle(_ event: Event) async throws
}

public final class InProcessEventPublisher: EventPublisher {
    public init()
    public func subscribe(_ handler: some EventHandler)
}
```

The composition root chooses what stands behind the protocols. `InProcessEventPublisher` ships
here and calls your handlers directly; a broker's driver, such as swift-events-kafka or
swift-events-valkey, is a separate package.

The contract is two rules:

- **Publishing returns once the batch is taken.** Taken means a broker has acknowledged every
  event, or every handler in the same process has handled it. Until then the caller keeps the
  batch, and when `publish` throws, whatever the error, the caller publishes the whole batch
  again.
- **Returning moves past an event; throwing hands it over again.** A handler is never moved past
  an event it has not finished.

**Key Features:**
- 🧱 **Broker-free modules**: a module links only this package, which has no dependencies. The
  composition root links the driver, and the module never sees it.
- 🔁 **At least once**: an event is handed over again until its handler returns.
- 🔑 **Ordered by key**: events with the same key reach each handler in the order they were
  published.
- 🧩 **Monolith and services from the same code**: the same handler and the same publishing code
  run over `InProcessEventPublisher` in one process and over a broker as services of their own.
- 🧪 **Easy to test**: subscribe a recording handler and assert right after `publish`, with no
  broker, task or sleep.

### Rules to know

- **Handlers must be safe to run twice.** Delivery is at least once, so an event can arrive
  again. Key a handler's write by the fact the event records, or by an id the event carries.
- **Only a key's own events are ordered.** Events with different keys may be published in any
  order. Give every event about one resource that resource's id as its key.
- **A handler that throws forever holds its topic.** To move past an event no retry can make
  acceptable, such as one that does not decode, log it and return.
- **Keep the batch until `publish` returns.** A publisher that must not lose an event records it
  in an outbox, in the same transaction as the change, and deletes the rows once `publish`
  returns.
- **Subscribe handlers before anything publishes.** In process, a batch published while no
  handler is subscribed is dropped, and a handler never sees what was published before it
  subscribed.

## 🏁 Getting Started

### Prerequisites

- Swift version: Swift 6.3+
- Platforms: macOS 15+ or Linux

To install or upgrade Swift, see https://www.swift.org/install/

### Adding as a dependency

Add the package to your `Package.swift`, and the `Events` product to the targets that publish or
handle events:

```swift
dependencies: [
    .package(url: "https://github.com/swift-microservices/swift-events.git", from: "1.0.0")
],
targets: [
    .target(
        name: "BookingApplication",
        dependencies: [
            .product(name: "Events", package: "swift-events")
        ]
    )
]
```

### Usage

#### Publishing

Encode your own model into events and publish them. `LoanEvent` and its encoding are yours.

```swift
import Events

struct LoanEventRelay {
    let publisher: any EventPublisher

    func publish(_ loanEvents: [LoanEvent]) async throws {
        var events: [Event] = []
        for loanEvent in loanEvents {
            let key = Array(loanEvent.loanID.uuidString.lowercased().utf8)
            let value: [UInt8] = try loanEvent.serializedBytes()
            events.append(Event(key: key, value: value))
        }

        // Returns once every event is taken; throws when the batch is to be published again.
        try await publisher.publish(events)
    }
}
```

#### Handling

A handler decodes an event and acts on it. It names no broker.

```swift
import Events

struct LoanEventHandler: EventHandler {
    let recordBookBorrow: RecordBookBorrowUseCase

    func handle(_ event: Event) async throws {
        // Returning moves past the event; throwing hands it over again.
        let loanEvent = try LoanEvent(serializedBytes: event.value)
        try await recordBookBorrow(input: RecordBookBorrowUseCaseInput(loanEvent))
    }
}
```

#### Between modules in one process

A modular monolith builds one `InProcessEventPublisher` per topic, subscribes the handlers of the
modules that react to it, and hands it to the module that publishes. Publishing calls each
handler directly and returns once all have handled the batch, so the caller's outbox is the only
place an event waits. There is nothing to run.

```swift
import Events

let loanEvents = InProcessEventPublisher()

// Subscribe every handler before anything publishes.
loanEvents.subscribe(loanEventHandler)
let loanEventRelay = LoanEventRelay(publisher: loanEvents)
```

A handler's error reaches the caller as it was thrown, and the batch stays with the caller. A
batch published while no handler is subscribed is dropped.

#### Testing

Subscribe a handler that records what it is handed. It has run by the time `publish` returns, so
a test asserts right after the call it is testing:

```swift
import Events
import Synchronization
import Testing

final class RecordingHandler: EventHandler {
    private let recorded = Mutex<[Event]>([])

    var events: [Event] {
        recorded.withLock { $0 }
    }

    func handle(_ event: Event) async throws {
        recorded.withLock { $0.append(event) }
    }
}

@Test func publishesTheLoanEvent() async throws {
    let loanEvents = InProcessEventPublisher()
    let recorder = RecordingHandler()
    loanEvents.subscribe(recorder)
    let loanEventRelay = LoanEventRelay(publisher: loanEvents)

    try await loanEventRelay.publish([loanEvent])

    #expect(recorder.events.count == 1)
}
```

#### Using a broker

In production, the composition root picks a driver. With
[swift-events-kafka](https://github.com/swift-microservices/swift-events-kafka), a publisher and
a subscriber are built over a `KafkaProducer` and a `KafkaConsumer` from swift-kafka-client, and
the subscriber runs in your `ServiceGroup`:

```swift
import EventsKafka
import Kafka

let loanEventPublisher = KafkaEventPublisher(producer: producer, topic: "loan-events")
let loanEventSubscriber = KafkaEventSubscriber(
    consumer: consumer,
    messages: messages,
    handler: loanEventHandler,
    logger: logger
)
```

The handler and the publishing code are unchanged: only the driver differs.
[swift-events-valkey](https://github.com/swift-microservices/swift-events-valkey) is wired the same
way, over a Valkey client and a stream.

## 📘 Documentation

- [API Documentation](https://swiftpackageindex.com/swift-microservices/swift-events/documentation)
  - the full reference on Swift Package Index
- [Publishing and subscribing](https://swiftpackageindex.com/swift-microservices/swift-events/documentation/events/publishingandsubscribing)
  - what publishing and handling promise, and what they leave to the application

Drivers:

| Package | Broker |
| --- | --- |
| [swift-events-kafka](https://github.com/swift-microservices/swift-events-kafka) | Apache Kafka over swift-kafka-client |
| [swift-events-valkey](https://github.com/swift-microservices/swift-events-valkey) | Valkey streams over valkey-swift |

Each driver proves the delivery contract in its own tests, against its own broker.

## 🧰 Release Info

- Versioning: [Semantic Versioning](https://semver.org). Not released yet: the public API may
  change until 1.0.0, and CI's API breakage check turns on from that release.
- Release notes: [GitHub Releases](https://github.com/swift-microservices/swift-events/releases)
- Version compatibility: CI tests Swift 6.3 and 6.4 (plus nightly toolchains) on Linux x86_64 and
  aarch64, and builds with the static Linux SDK.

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
