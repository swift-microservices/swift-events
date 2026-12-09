// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Testing

@Suite(.timeLimit(.minutes(1)))
struct MemoryTransportTests {
    @Test func publishingToAFullBufferThrowsBufferFull() async throws {
        let bus = makeBus(capacity: 2)
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }

        try await bus.publish(OrderPlaced(orderId: 1))
        try await bus.publish(OrderPlaced(orderId: 2))
        let error = await #expect(throws: EventBusError.self) {
            try await bus.publish(OrderPlaced(orderId: 3))
        }
        #expect(error?.code == .bufferFull)
    }

    @Test func anEventTakesOneBufferSlotForAllItsGroups() async throws {
        let bus = makeBus(capacity: 1)
        let groups = Recorder<String>()
        for group in ["billing", "email"] {
            bus.subscribe(to: OrderPlaced.self, group: group) { _, context in
                groups.record(context.group)
            }
        }

        try await bus.publish(OrderPlaced(orderId: 1))
        try await runUntilDrained(bus)

        #expect(await groups.all().sorted() == ["billing", "email"])
    }

    @Test func publishingAfterShutdownThrowsStopped() async throws {
        let bus = makeBus()
        try await runUntilDrained(bus)

        let error = await #expect(throws: EventBusError.self) {
            try await bus.publish(OrderPlaced(orderId: 1))
        }
        #expect(error?.code == .stopped)
        #expect(error?.eventName == OrderPlaced.eventName)
    }

    @Test func eventsWithoutSubscribersTakeNoBufferSpace() async throws {
        let bus = makeBus(capacity: 1)
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }

        try await bus.publish(UserRegistered(email: "user@example.com"))
        await #expect(throws: Never.self, "The unsubscribed event must have been dropped") {
            try await bus.publish(OrderPlaced(orderId: 1))
        }
    }
}
