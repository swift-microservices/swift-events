// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events

struct TransportFailure: Error {}

/// A transport whose delivery stream fails straight away, like a broker
/// connection dropping.
struct FailingTransport: EventTransport {
    typealias Receipt = Void

    func registerSubscription(_ key: EventSubscriptionKey) {}

    func publish(_ envelope: EventEnvelope) async throws {}

    func withDeliveries(
        _ body: (AsyncThrowingStream<EventDelivery<Void>, any Error>) async throws -> Void
    ) async throws {
        let (deliveries, continuation) = AsyncThrowingStream.makeStream(of: EventDelivery<Void>.self)
        continuation.finish(throwing: TransportFailure())
        try await body(deliveries)
    }

    func acknowledge(_ delivery: EventDelivery<Void>) async throws {}

    func stop() {}
}
