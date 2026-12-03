# ``Events``

Publish one topic's events and handle them, in process or through a broker.

## Overview

`Events` is two protocols and has no dependencies. A use case publishes batches of ``Event``
values to one topic through `any` ``EventPublisher``, and an ``EventHandler`` is what a module
writes to react to them.

The composition root chooses what stands behind them. An ``InProcessEventPublisher`` ships here:
it hands each event to the handlers subscribed to it, in the same process, and is what a modular
monolith and a test use. The driver for a broker lives in a separate package, such as
swift-events-kafka or swift-events-valkey, which only the composition root links.

An event is a key and a payload of bytes: a publisher orders by the key and never reads the
payload, so the encoding is the application's.

The contract is two rules. Publishing returns once every event is taken, and until then the
caller keeps the batch. Returning from a handler moves past the event, and throwing hands it over
again.

### Example

A module publishes through whichever publisher it is given, and writes a handler:

```swift
import Events

struct BorrowBookUseCase {
    let loanEvents: any EventPublisher

    func callAsFunction(input: BorrowBookUseCaseInput) async throws {
        // ...
        try await loanEvents.publish([event])
    }
}

struct LoanEventHandler: EventHandler {
    let recordBookBorrow: RecordBookBorrowUseCase

    func handle(_ event: Event) async throws {
        let loanEvent = try LoanEvent(serializedBytes: event.value)
        try await recordBookBorrow(input: RecordBookBorrowUseCaseInput(loanEvent))
    }
}
```

The composition root of a modular monolith builds one in-process publisher per topic and
subscribes the handlers to it:

```swift
let loanEvents = InProcessEventPublisher()
loanEvents.subscribe(LoanEventHandler(recordBookBorrow: recordBookBorrow))

let borrowBook = BorrowBookUseCase(loanEvents: loanEvents)
```

## Topics

### Publishing

- ``Event``
- ``EventPublisher``

### Handling

- ``EventHandler``

### In process

- ``InProcessEventPublisher``

### Design

- <doc:PublishingAndSubscribing>
