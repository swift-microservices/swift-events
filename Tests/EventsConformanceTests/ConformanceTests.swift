// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Synchronization
import Testing

// This target is built without the NonisolatedNonsendingByDefault upcoming
// feature, as most packages are, to check that their conformances compile and
// behave as written in the documentation.

struct OrderPlaced: Event {
    static let eventName = "orders.order-placed.v1"
    let orderId: Int
}

struct AddTenant: EventMiddleware {
    func publish(
        _ envelope: EventEnvelope,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        var envelope = envelope
        envelope.headers["tenant"] = "acme"
        try await next(envelope)
    }

    func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        try await next(envelope)
    }
}

/// A transport written the way a broker transport package would write one.
final class WrappingTransport: EventTransport {
    typealias Receipt = Void

    let base: MemoryTransport = .memory

    func register(_ subscription: EventSubscription) {
        base.register(subscription)
    }

    func publish(_ envelope: EventEnvelope) async throws {
        try await base.publish(envelope)
    }

    func withDeliveries(_ body: nonisolated(nonsending) (MemoryTransport.Deliveries) async throws -> Void) async throws {
        try await base.withDeliveries(body)
    }

    func acknowledge(_ delivery: EventDelivery<Void>) async throws {}

    func stop() {
        base.stop()
    }
}

/// A subscriber a module's own tests might use in place of a bus.
final class SubscriptionRecorder: EventSubscriber {
    let groups = Mutex<[String]>([])

    func subscribe<E: Event>(
        to eventType: E.Type,
        group: String,
        handler: nonisolated(nonsending) @escaping @Sendable (E, EventContext) async throws -> Void
    ) {
        groups.withLock { $0.append(group) }
    }
}

struct CreateInvoice: EventHandler {
    static let group = "billing.create-invoice"

    func handle(_ event: OrderPlaced, context: EventContext) async throws {}
}

@Suite(.timeLimit(.minutes(1)))
struct ConformanceTests {
    @Test func aMiddlewareAndATransportWrittenOutsideTheFeatureRun() async throws {
        let transport = WrappingTransport()
        let bus = EventBus(transport) {
            AddTenant()
        }
        let tenants = Mutex<[String?]>([])
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, context in
            tenants.withLock { $0.append(context.headers["tenant"]) }
        }

        try await bus.publish(OrderPlaced(orderId: 1))
        transport.stop()
        try await bus.run()

        #expect(tenants.withLock { $0 } == ["acme"], "The middleware ran on publish")
    }

    @Test func aHandlerSubscribesThroughACustomSubscriber() {
        let subscriber = SubscriptionRecorder()

        subscriber.subscribe(CreateInvoice())

        #expect(subscriber.groups.withLock { $0 } == [CreateInvoice.group])
    }
}
