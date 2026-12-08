// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Synchronization

/// In-process transport.
///
/// Events live in memory only and are lost if the process exits before they
/// are handled. Payloads are still encoded, so moving to another transport
/// later doesn't change behaviour.
///
/// The buffer holds up to `capacity` events. Publishing to a full buffer throws
/// ``EventBusError/Code/bufferFull`` instead of waiting, so a handler that
/// publishes can never deadlock the bus.
public final class MemoryTransport: EventTransport {
    public typealias Receipt = Void

    /// An event waiting in the buffer, with the groups that will receive it.
    struct PendingEvent: Sendable {
        let envelope: EventEnvelope
        let groups: [String]
    }

    private struct State {
        /// Subscribed groups, by event name.
        var subscriptions: [String: Set<String>] = [:]
        var isStopped = false
        var isConsumed = false
    }

    private let state = Mutex(State())
    private let events: AsyncStream<PendingEvent>
    private let continuation: AsyncStream<PendingEvent>.Continuation

    init(capacity: Int) {
        precondition(capacity > 0, "MemoryTransport capacity must be at least 1")
        (events, continuation) = AsyncStream.makeStream(
            of: PendingEvent.self,
            bufferingPolicy: .bufferingOldest(capacity)
        )
    }

    public func registerSubscription(_ key: EventSubscriptionKey) {
        state.withLock { _ = $0.subscriptions[key.eventName, default: []].insert(key.group) }
    }

    public func publish(_ envelope: EventEnvelope) async throws {
        let groups = try state.withLock { state in
            guard !state.isStopped else {
                throw EventBusError(code: .stopped, eventName: envelope.name)
            }
            return state.subscriptions[envelope.name] ?? []
        }
        guard !groups.isEmpty else { return }

        // One buffer slot per event, so every group gets it or none does.
        switch continuation.yield(PendingEvent(envelope: envelope, groups: groups.sorted())) {
        case .enqueued:
            return
        case .dropped:
            throw EventBusError(code: .bufferFull, eventName: envelope.name)
        case .terminated:
            throw EventBusError(code: .stopped, eventName: envelope.name)
        @unknown default:
            throw EventBusError(code: .stopped, eventName: envelope.name)
        }
    }

    public func withDeliveries(_ body: (Deliveries) async throws -> Void) async throws {
        state.withLock { state in
            precondition(!state.isConsumed, "MemoryTransport deliveries consumed twice. Is the EventBus running twice?")
            state.isConsumed = true
        }
        try await body(Deliveries(events: events))
    }

    /// Nothing to acknowledge: events leave memory once delivered.
    public func acknowledge(_ delivery: EventDelivery<Void>) async throws {}

    public func stop() {
        state.withLock { $0.isStopped = true }
        continuation.finish()
    }
}

extension EventTransport where Self == MemoryTransport {
    /// In-process, non-durable transport buffering up to 10,000 events.
    public static var memory: MemoryTransport { .memory(capacity: 10_000) }

    /// In-process, non-durable transport buffering up to `capacity` events.
    public static func memory(capacity: Int) -> MemoryTransport {
        MemoryTransport(capacity: capacity)
    }
}
