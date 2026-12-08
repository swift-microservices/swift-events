// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Synchronization

/// Subscription key to type-erased handler.
final class EventRegistry: Sendable {
    typealias Handler = @Sendable (EventEnvelope, EventContext) async throws -> Void

    private struct State {
        var handlers: [EventSubscriptionKey: Handler] = [:]
        var isClosed = false
    }

    private let state = Mutex(State())

    func register(_ key: EventSubscriptionKey, handler: @escaping Handler) {
        state.withLock { state in
            precondition(!state.isClosed, "subscribe(\(key.eventName), group: \(key.group)) called after the EventBus started running")
            precondition(state.handlers[key] == nil, "Duplicate subscription to \(key.eventName) in group \(key.group)")
            state.handlers[key] = handler
        }
    }

    func close() {
        state.withLock { $0.isClosed = true }
    }

    func handler(for key: EventSubscriptionKey) -> Handler? {
        state.withLock { $0.handlers[key] }
    }
}
