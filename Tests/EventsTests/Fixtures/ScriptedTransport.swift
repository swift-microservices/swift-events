// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Synchronization

struct TransportFailure: Error {}

/// A transport whose deliveries the test sends one by one, as a broker would,
/// with an `Int` receipt like a broker's offset.
final class ScriptedTransport: EventTransport {
    typealias Receipt = Int

    private let deliveries: AsyncThrowingStream<EventDelivery<Int>, any Error>
    private let continuation: AsyncThrowingStream<EventDelivery<Int>, any Error>.Continuation
    private let state = Mutex((published: [EventEnvelope](), acknowledged: [Int]()))

    var published: [EventEnvelope] { state.withLock { $0.published } }
    var acknowledged: [Int] { state.withLock { $0.acknowledged } }

    init() {
        (deliveries, continuation) = AsyncThrowingStream.makeStream(of: EventDelivery<Int>.self)
    }

    /// Delivers `envelope` to `group`, with `receipt` as its receipt.
    func deliver(_ envelope: EventEnvelope, to group: String, receipt: Int) {
        continuation.yield(EventDelivery(receipt: receipt, group: group, envelope: envelope))
    }

    /// Fails the delivery stream, like a dropped broker connection.
    func fail(with error: any Error) {
        continuation.finish(throwing: error)
    }

    func register(_ subscription: EventSubscription) {}

    func publish(_ envelope: EventEnvelope) async throws {
        state.withLock { $0.published.append(envelope) }
    }

    func withDeliveries(
        _ body: nonisolated(nonsending) (AsyncThrowingStream<EventDelivery<Int>, any Error>) async throws -> Void
    ) async throws {
        try await body(deliveries)
    }

    func acknowledge(_ delivery: EventDelivery<Int>) async throws {
        state.withLock { $0.acknowledged.append(delivery.receipt) }
    }

    func stop() {
        continuation.finish()
    }
}
