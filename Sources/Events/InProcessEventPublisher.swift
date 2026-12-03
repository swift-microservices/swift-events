// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Synchronization

/// A publisher that hands one topic's events to handlers in the same process.
///
/// Publishing is a direct call. Each event is handed to every subscribed handler in turn, on the
/// caller's own task, and ``publish(_:)`` returns once all of them have handled it. Nothing is
/// queued, copied or kept, and nothing runs in the background: the caller's outbox holds a batch
/// until every handler is done with it, which is what makes delivery at least once without a
/// broker.
///
/// A modular monolith builds one publisher per topic, subscribes the handlers of the modules that
/// react to it, and hands the publisher to the module that publishes:
///
/// ```swift
/// let loanEvents = InProcessEventPublisher()
/// loanEvents.subscribe(LoanEventHandler(recordBookBorrow: recordBookBorrow))
///
/// let borrowBook = BorrowBookUseCase(loanEvents: loanEvents)
/// ```
///
/// A test does the same with a handler that records what it is handed. The handler has run by
/// the time ``publish(_:)`` returns, so the test asserts right after the call it is testing.
public final class InProcessEventPublisher: EventPublisher {
    private let handlers = Mutex<[any EventHandler]>([])

    /// Creates a publisher for one topic, with no handlers yet.
    public init() {}

    /// Subscribes a handler to every batch published from now on.
    ///
    /// Handlers are handed each event in the order they were subscribed. Subscribe every handler
    /// before anything publishes: a handler subscribed later never sees the earlier batches, and
    /// a batch published while there is no handler at all is dropped.
    ///
    /// - Parameter handler: What handles each event.
    public func subscribe(_ handler: some EventHandler) {
        handlers.withLock { $0.append(handler) }
    }

    /// Hands each event to every handler in turn, in the order given, and returns once all have
    /// handled it.
    ///
    /// With no handler subscribed there is nobody to hand an event to, and the batch is dropped.
    ///
    /// - Parameter events: The events to publish.
    /// - Throws: The error a handler threw, as it threw it. The handlers before that one have
    ///   already handled the event, and will handle it again when the batch is published again.
    public func publish(_ events: [Event]) async throws {
        let handlers = self.handlers.withLock { $0 }

        for event in events {
            for handler in handlers {
                try await handler.handle(event)
            }
        }
    }
}
