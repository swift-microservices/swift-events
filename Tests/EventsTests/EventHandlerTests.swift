// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Testing

struct RecordOrder: EventHandler {
    static let group = "billing.record-order"
    let orders: Recorder<(OrderPlaced, EventContext)>

    func handle(_ event: OrderPlaced, context: EventContext) async throws {
        orders.record((event, context))
    }
}

@Suite(.timeLimit(.minutes(1)))
struct EventHandlerTests {
    @Test func aSubscribedHandlerHandlesItsEventInItsGroup() async throws {
        let bus = makeBus()
        let orders = Recorder<(OrderPlaced, EventContext)>()
        bus.subscribe(RecordOrder(orders: orders))

        try await bus.publish(OrderPlaced(orderId: 7))
        try await runUntilDrained(bus)

        let (event, context) = try #require(await orders.all().first)
        #expect(event == OrderPlaced(orderId: 7))
        #expect(context.group == RecordOrder.group)
    }

    @Test func aHandlerCanBeCalledDirectlyInATest() async throws {
        let orders = Recorder<(OrderPlaced, EventContext)>()
        let context = EventContext(eventName: OrderPlaced.eventName, group: RecordOrder.group)

        try await RecordOrder(orders: orders).handle(OrderPlaced(orderId: 3), context: context)

        let (event, _) = try #require(await orders.all().first)
        #expect(event == OrderPlaced(orderId: 3))
    }
}
