// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Synchronization

/// A memory transport that records acknowledgements, and can fail them.
final class RecordingTransport: EventTransport {
    typealias Receipt = Void

    private let base: MemoryTransport = .memory
    private let acknowledgementError: (any Error)?
    private let acknowledgedIDs = Mutex<[EventID]>([])

    var acknowledged: [EventID] { acknowledgedIDs.withLock { $0 } }

    init(failingAcknowledgementsWith error: (any Error)? = nil) {
        acknowledgementError = error
    }

    func register(_ subscription: EventSubscription) {
        base.register(subscription)
    }

    func publish(_ envelope: EventEnvelope) async throws {
        try await base.publish(envelope)
    }

    func withDeliveries(_ body: nonisolated(nonsending) (MemoryTransport.Deliveries) async throws -> Void) async throws {
        try await base.withDeliveries(body)
    }

    func acknowledge(_ delivery: EventDelivery<Void>) async throws {
        if let acknowledgementError { throw acknowledgementError }
        acknowledgedIDs.withLock { $0.append(delivery.envelope.id) }
    }

    func stop() {
        base.stop()
    }
}
