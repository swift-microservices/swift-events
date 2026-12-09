// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import MetricsTestKit
import ServiceLifecycleTestKit
import Testing

@Suite(.timeLimit(.minutes(1)))
struct MetricsEventMiddlewareTests {
    let metrics = TestMetrics()
    let event = ("event", OrderPlaced.eventName)

    @Test func handlingIsCountedByOutcomeAndTimed() async throws {
        let bus = EventBus(.memory) {
            MetricsEventMiddleware(factory: metrics)
        }
        bus.subscribe(to: OrderPlaced.self, group: "billing") { event, _ in
            if event.orderId == 2 { throw HandlerFailure() }
        }
        bus.subscribe(to: OrderPlacedWithTextId.self, group: "email") { _, _ in }

        try await bus.publish(OrderPlaced(orderId: 1))
        try await bus.publish(OrderPlaced(orderId: 2))
        try await runUntilDrained(bus)

        let billing = ("group", "billing")
        #expect(metrics.counterTotal(label: "events.published", dimensions: [event]) == 2)
        #expect(handled(billing, "success") == 1)
        #expect(handled(billing, "failure") == 1)
        #expect(handled(("group", "email"), "decoding_failure") == 2)
        #expect(try metrics.expectTimer("events.handler.duration", [event, billing]).values.count == 2)
    }

    @Test func handlersInterruptedByShutdownAreNotRecorded() async throws {
        let bus = EventBus(.memory) {
            MetricsEventMiddleware(factory: metrics)
        }
        let gate = Gate()
        let started = Recorder<Void>()
        bus.subscribe(to: OrderPlaced.self, group: "billing") { event, _ in
            started.record(())
            await gate.wait()
            // Fails with .stopped: the bus is shutting down.
            try await bus.publish(InvoiceCreated(orderId: event.orderId))
        }

        try await bus.publish(OrderPlaced(orderId: 1))
        try await runUntilShutdown(bus) { trigger in
            _ = await started.next(1)
            trigger.triggerGracefulShutdown()
            gate.open()
        }

        #expect(metrics.counters(label: "events.handled").isEmpty)
    }

    @Test func failedPublishesAreNotCounted() async throws {
        let bus = EventBus(.memory(capacity: 1)) {
            MetricsEventMiddleware(factory: metrics)
        }
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }

        try await bus.publish(OrderPlaced(orderId: 1))
        await #expect(throws: EventBusError.self) {
            try await bus.publish(OrderPlaced(orderId: 2))
        }

        #expect(metrics.counterTotal(label: "events.published", dimensions: [event]) == 1)
    }

    private func handled(_ group: (String, String), _ outcome: String) -> Int64 {
        metrics.counterTotal(label: "events.handled", dimensions: [event, group, ("outcome", outcome)])
    }
}
