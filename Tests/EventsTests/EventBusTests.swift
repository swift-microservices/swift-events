// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import InMemoryLogging
import Logging
import Synchronization
import Testing

@Suite(.timeLimit(.minutes(1)))
struct EventBusTests {
    struct Delivery {
        @Test func eachGroupReceivesItsOwnCopy() async throws {
            let bus = makeBus()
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

        @Test func handlerReceivesTheDecodedEventAndItsContext() async throws {
            let bus = EventBus(.memory, options: .init(source: "/orders"))
            let received = Recorder<(OrderPlaced, EventContext)>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { event, context in
                received.record((event, context))
            }

            try await bus.publish(OrderPlaced(orderId: 7), headers: ["tenant": "acme"])
            try await runUntilDrained(bus)

            let (event, context) = try #require(await received.all().first)
            #expect(event == OrderPlaced(orderId: 7))
            #expect(context.eventName == OrderPlaced.eventName)
            #expect(context.group == "billing")
            #expect(context.source == "/orders")
            #expect(context.headers == ["tenant": "acme"])
        }

        @Test func aFailingHandlerDoesNotStopLaterDeliveries() async throws {
            try await confirmation(expectedCount: 2) { handled in
                let bus = makeBus(maxConcurrentHandlers: 1)
                bus.subscribe(to: OrderPlaced.self, group: "billing") { event, _ in
                    handled()
                    if event.orderId == 1 { throw HandlerFailure() }
                }

                try await bus.publish(OrderPlaced(orderId: 1))
                try await bus.publish(OrderPlaced(orderId: 2))
                try await runUntilDrained(bus)
            }
        }
    }

    struct Flows {
        @Test func aPublishedEventStartsAFlow() async throws {
            let bus = makeBus()
            let contexts = Recorder<EventContext>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { _, context in
                contexts.record(context)
            }

            try await bus.publish(OrderPlaced(orderId: 1))
            try await runUntilDrained(bus)

            let context = try #require(await contexts.all().first)
            #expect(context.correlationId == context.eventId, "A new flow is correlated by its first event")
            #expect(context.causationId == nil)
        }

        @Test func anEventPublishedByAHandlerJoinsItsFlow() async throws {
            let bus = makeBus()
            let orders = Recorder<EventContext>()
            let invoices = Recorder<EventContext>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { event, context in
                orders.record(context)
                try await bus.publish(InvoiceCreated(orderId: event.orderId))
            }
            bus.subscribe(to: InvoiceCreated.self, group: "email") { _, context in
                invoices.record(context)
            }

            try await whileRunning(bus) {
                try await bus.publish(OrderPlaced(orderId: 1))
                let order = try #require(await orders.next(1).first)
                let invoice = try #require(await invoices.next(1).first)
                #expect(invoice.correlationId == order.correlationId)
                #expect(invoice.causationId == order.eventId)
            }
        }

        @Test func thePartitionKeyComesFromTheEvent() async throws {
            let bus = makeBus()
            let keys = Recorder<String?>()
            bus.subscribe(to: OrderShipped.self, group: "email") { _, context in
                keys.record(context.partitionKey)
            }

            try await bus.publish(OrderShipped(orderId: 7))
            try await runUntilDrained(bus)

            #expect(await keys.all() == ["order-7"])
        }
    }

    struct Concurrency {
        /// Tracks how many handlers run at once.
        final class Gauge: Sendable {
            private let state = Mutex((current: 0, peak: 0))
            var current: Int { state.withLock { $0.current } }
            var peak: Int { state.withLock { $0.peak } }
            func enter() {
                state.withLock {
                    $0.current += 1
                    $0.peak = max($0.peak, $0.current)
                }
            }
            func leave() { state.withLock { $0.current -= 1 } }
        }

        @Test func atMostMaxConcurrentHandlersRunAtOnce() async throws {
            let bus = makeBus(maxConcurrentHandlers: 2)
            let gauge = Gauge()
            let gate = Gate()
            let started = Recorder<Void>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in
                gauge.enter()
                started.record(())
                await gate.wait()
                gauge.leave()
            }

            for id in 1...6 {
                try await bus.publish(OrderPlaced(orderId: id))
            }
            try await whileRunning(bus) {
                _ = await started.next(2)
                #expect(gauge.current == 2, "Two handlers hold their slots while the gate is closed")
                gate.open()
                _ = await started.next(4)
            }

            #expect(gauge.peak == 2, "No more than maxConcurrentHandlers handlers may run at once")
        }

        @Test func oneConcurrentHandlerKeepsPublishOrder() async throws {
            let bus = makeBus(maxConcurrentHandlers: 1)
            let orderIds = Recorder<Int>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { event, _ in
                orderIds.record(event.orderId)
            }

            for id in 1...20 {
                try await bus.publish(OrderPlaced(orderId: id))
            }
            try await runUntilDrained(bus)

            #expect(await orderIds.all() == Array(1...20))
        }
    }

    struct Shutdown {
        @Test func gracefulShutdownHandlesEveryPublishedEvent() async throws {
            try await confirmation(expectedCount: 5) { handled in
                let bus = makeBus()
                bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in
                    // Still running when shutdown starts.
                    try await Task.sleep(for: .milliseconds(10))
                    handled()
                }

                for id in 1...5 {
                    try await bus.publish(OrderPlaced(orderId: id))
                }
                try await runUntilDrained(bus)
            }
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

        @Test func aFailingTransportStopsTheBusWithItsError() async throws {
            let bus = EventBus(FailingTransport())

            await #expect(throws: TransportFailure.self) {
                try await bus.run()
            }
        }
    }

    struct Acknowledgement {
        @Test func deliveriesAreAcknowledgedWhetherOrNotTheHandlerSucceeds() async throws {
            let transport = RecordingTransport()
            let bus = EventBus(transport)
            bus.subscribe(to: OrderPlaced.self, group: "billing") { event, _ in
                if event.orderId == 1 { throw HandlerFailure() }
            }

            try await bus.publish(OrderPlaced(orderId: 1))
            try await bus.publish(OrderPlaced(orderId: 2))
            try await runUntilDrained(bus)

            #expect(transport.acknowledged.count == 2)
        }

        @Test func cancelledHandlersAreLeftUnacknowledged() async throws {
            let transport = RecordingTransport()
            let bus = EventBus(transport)
            let started = Recorder<Void>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in
                started.record(())
                try await Task.sleep(for: .seconds(60))
            }

            try await whileRunning(bus) {
                try await bus.publish(OrderPlaced(orderId: 1))
                _ = await started.next(1)
            }

            #expect(transport.acknowledged.isEmpty, "A durable transport must deliver cancelled events again")
        }

        @Test func acknowledgementFailuresAreLogged() async throws {
            let logs = InMemoryLogHandler()
            let bus = EventBus(RecordingTransport(failingAcknowledgementsWith: TransportFailure()))
            bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }

            try await bus.publish(OrderPlaced(orderId: 1))
            try await withLogger(handler: logs) { _ in
                try await runUntilDrained(bus)
            }

            #expect(logs.contains(.error, "Failed to acknowledge delivery"))
        }
    }

    struct Logs {
        @Test func handlerLogsCarryTheEventsMetadata() async throws {
            let logs = InMemoryLogHandler()
            let bus = makeBus()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in
                Logger.current.info("Creating invoice")
            }

            try await bus.publish(OrderPlaced(orderId: 1))
            try await withLogger(handler: logs) { _ in
                try await runUntilDrained(bus)
            }

            let entry = try #require(logs.entries.first { $0.message == "Creating invoice" })
            #expect(entry.metadata["event.name"] == .string(OrderPlaced.eventName))
            #expect(entry.metadata["event.group"] == "billing")
            #expect(entry.metadata["event.id"] != nil)
            #expect(entry.metadata["event.correlation_id"] != nil)
        }

        @Test func decodingFailuresAreLoggedApartFromHandlerFailures() async throws {
            let logs = InMemoryLogHandler()
            let bus = makeBus()
            bus.subscribe(to: OrderPlacedWithTextId.self, group: "billing") { _, _ in
                Issue.record("The handler must not run when the payload doesn't decode")
            }

            try await bus.publish(OrderPlaced(orderId: 1))
            try await withLogger(handler: logs) { _ in
                try await runUntilDrained(bus)
            }

            #expect(logs.contains(.error, "Failed to decode event payload"))
            #expect(logs.contains(.error, "Event handler failed") == false)
        }
    }

    struct Preconditions {
        @Test func subscribingAfterTheBusStartsCrashes() async {
            await #expect(processExitsWith: .failure) {
                let bus = makeBus()
                try await runUntilDrained(bus)
                bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }
            }
        }

        @Test func subscribingTwiceToOneGroupCrashes() async {
            await #expect(processExitsWith: .failure) {
                let bus = makeBus()
                bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }
                bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }
            }
        }

        @Test func zeroConcurrentHandlersCrashes() async {
            await #expect(processExitsWith: .failure) {
                _ = EventBusOptions(maxConcurrentHandlers: 0)
            }
        }
    }
}
