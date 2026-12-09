// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Synchronization

/// The handlers subscribed to the bus, by subscription.
final class EventRegistry: Sendable {
    typealias Handler = @Sendable (EventEnvelope, EventContext) async throws -> Void

    private struct State {
        var handlers: [EventSubscription: Handler] = [:]
        var isClosed = false
    }

    private let state = Mutex(State())

    func register(_ subscription: EventSubscription, handler: @escaping Handler) {
        state.withLock { state in
            precondition(
                !state.isClosed,
                "Subscribed to \(subscription.eventName) in group \(subscription.group) after the EventBus started running"
            )
            precondition(
                state.handlers[subscription] == nil,
                "Duplicate subscription to \(subscription.eventName) in group \(subscription.group)"
            )
            state.handlers[subscription] = handler
        }
    }

    func close() {
        state.withLock { $0.isClosed = true }
    }

    func handler(for subscription: EventSubscription) -> Handler? {
        state.withLock { $0.handlers[subscription] }
    }
}
