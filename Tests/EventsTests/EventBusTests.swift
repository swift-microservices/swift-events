// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Foundation
import InMemoryLogging
import Logging
import ServiceLifecycleTestKit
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

        @Test func eventsWithTheSamePartitionKeyAreHandledOneAtATimeInOrder() async throws {
            let bus = makeBus(maxConcurrentHandlers: 4)
            let gate = Gate()
            let started = Recorder<OrderStep>()
            bus.subscribe(to: OrderStep.self, group: "fulfilment") { step, _ in
                started.record(step)
                if step.orderId == 1 && step.step == 1 { await gate.wait() }
            }

            for orderId in [1, 2] {
                for step in 1...3 {
                    try await bus.publish(OrderStep(orderId: orderId, step: step))
                }
            }
            try await runUntilShutdown(bus) { _ in
                // Order 1's first step holds its key; order 2's steps carry on.
                let first = await started.next(4)
                #expect(first.filter { $0.orderId == 1 }.map(\.step) == [1], "Order 1's later steps wait for its first")
                gate.open()
            }

            let rest = await started.all()
            #expect(rest.filter { $0.orderId == 1 }.map(\.step) == [2, 3])
        }

        @Test func aDeliveryQueuedBehindItsKeyRunsWhileTheBusRuns() async throws {
            let bus = makeBus()
            let gate = Gate()
            let handled = Recorder<OrderStep>()
            bus.subscribe(to: OrderStep.self, group: "fulfilment") { step, _ in
                if step.orderId == 1 && step.step == 1 { await gate.wait() }
                handled.record(step)
            }

            // Order 1's second step waits behind its first; order 2 arrives after both.
            try await bus.publish(OrderStep(orderId: 1, step: 1))
            try await bus.publish(OrderStep(orderId: 1, step: 2))
            try await bus.publish(OrderStep(orderId: 2, step: 1))
            try await whileRunning(bus) {
                let orderTwo = await handled.next(1)
                #expect(orderTwo.map(\.orderId) == [2], "Order 2 isn't held up by order 1")
                gate.open()
                let orderOne = await handled.next(2)
                #expect(orderOne.map(\.step) == [1, 2], "Order 1's second step runs once its first finishes, before shutdown")
            }
        }
    }

    struct Shutdown {
        @Test func gracefulShutdownHandlesEveryDeliveryAlreadyReceived() async throws {
            let transport = RecordingTransport()
            let bus = EventBus(transport, options: .init(maxConcurrentHandlers: 1))
            let gate = Gate()
            let started = Recorder<Int>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { event, _ in
                started.record(event.orderId)
                await gate.wait()
            }

            for id in 1...3 {
                try await bus.publish(OrderPlaced(orderId: id))
            }
            try await runUntilShutdown(bus) { trigger in
                _ = await started.next(1)
                trigger.triggerGracefulShutdown()
                gate.open()
            }

            #expect(transport.acknowledged.count == 3)
        }

        @Test func aFollowUpPublishedDuringShutdownFailsAndLeavesItsDeliveryUnacknowledged() async throws {
            let transport = RecordingTransport()
            let bus = EventBus(transport)
            let gate = Gate()
            let started = Recorder<Void>()
            let errors = Recorder<EventBusError>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { event, _ in
                started.record(())
                await gate.wait()
                do {
                    try await bus.publish(InvoiceCreated(orderId: event.orderId))
                } catch let error as EventBusError {
                    errors.record(error)
                    throw error
                }
            }

            try await bus.publish(OrderPlaced(orderId: 1))
            try await runUntilShutdown(bus) { trigger in
                _ = await started.next(1)
                trigger.triggerGracefulShutdown()
                gate.open()
            }

            #expect(await errors.all().map(\.code) == [.stopped])
            #expect(transport.acknowledged.isEmpty, "A durable transport must deliver the event again")
        }

        @Test func cancellationHandlesNothingMoreAndAcknowledgesNothing() async throws {
            let transport = RecordingTransport()
            let bus = EventBus(transport, options: .init(maxConcurrentHandlers: 1))
            let handled = Recorder<Int>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { event, _ in
                handled.record(event.orderId)
                try await Task.sleep(for: .seconds(60))
            }

            for id in 1...3 {
                try await bus.publish(OrderPlaced(orderId: id))
            }
            try await whileRunning(bus) {
                #expect(await handled.next(1) == [1])
            }

            #expect(await handled.all().isEmpty, "Deliveries still buffered must not be handled after cancellation")
            #expect(transport.acknowledged.isEmpty)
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

    struct Transports {
        static let order = EventEnvelope(name: OrderPlaced.eventName, source: "/orders", payload: Data(#"{"orderId":1}"#.utf8))

        @Test func aDeliveryWithNoHandlerIsLoggedAndAcknowledged() async throws {
            let logs = InMemoryLogHandler()
            let transport = ScriptedTransport()
            let bus = EventBus(transport)

            transport.deliver(Self.order, to: "unknown", receipt: 7)
            transport.stop()
            try await withLogger(handler: logs) { _ in
                try await bus.run()
            }

            #expect(logs.contains(.warning, "No handler registered for delivery"))
            #expect(transport.acknowledged == [7], "The transport's receipt comes back to acknowledge")
        }

        @Test func aFailingDeliveryStreamEndsRunAndLeavesHandlersUnacknowledged() async throws {
            let transport = ScriptedTransport()
            let bus = EventBus(transport)
            let started = Recorder<Void>()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in
                started.record(())
                try await Task.sleep(for: .seconds(60))
            }

            await #expect(throws: TransportFailure.self) {
                try await withThrowingTaskGroup { group in
                    group.addTask { try await bus.run() }
                    transport.deliver(Self.order, to: "billing", receipt: 1)
                    _ = await started.next(1)
                    transport.fail(with: TransportFailure())
                    try await group.waitForAll()
                }
            }
            #expect(transport.acknowledged.isEmpty)
        }
    }

    struct Payloads {
        @Test func eventsAreJSONWithSortedKeysAndRFC3339Dates() async throws {
            let transport = ScriptedTransport()
            let bus = EventBus(transport)
            let deliverAt = Date(timeIntervalSince1970: 1_765_000_000.25)

            try await bus.publish(OrderScheduled(orderId: 7, deliverAt: deliverAt))

            let payload = try #require(transport.published.first?.payload)
            #expect(String(decoding: payload, as: UTF8.self) == #"{"deliverAt":"2025-12-06T05:46:40.250Z","orderId":7}"#)
        }

        @Test(
            arguments: [
                ("2025-12-06T05:46:40.250Z", 1_765_000_000.25),
                ("2025-12-06T05:46:40Z", 1_765_000_000),
                ("2025-12-06T08:46:40+03:00", 1_765_000_000),
            ] as [(String, TimeInterval)]
        )
        func handlersReadRFC3339Dates(deliverAt: String, secondsSince1970: TimeInterval) async throws {
            let transport = ScriptedTransport()
            let bus = EventBus(transport)
            let received = Recorder<OrderScheduled>()
            bus.subscribe(to: OrderScheduled.self, group: "shipping") { event, _ in
                received.record(event)
            }

            let payload = Data(#"{"orderId":7,"deliverAt":"\#(deliverAt)"}"#.utf8)
            transport.deliver(EventEnvelope(name: OrderScheduled.eventName, source: "/orders", payload: payload), to: "shipping", receipt: 1)
            transport.stop()
            try await bus.run()

            #expect(await received.all().map(\.deliverAt) == [Date(timeIntervalSince1970: secondsSince1970)])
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

        @Test func handlerFailuresAreLoggedWithTheEventAndTheError() async throws {
            let logs = InMemoryLogHandler()
            let bus = makeBus()
            bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in
                throw HandlerFailure()
            }

            try await bus.publish(OrderPlaced(orderId: 1))
            try await withLogger(handler: logs) { _ in
                try await runUntilDrained(bus)
            }

            let entry = try #require(logs.entries.first { $0.message == "Event handler failed" })
            #expect(entry.level == .error)
            #expect(entry.error is HandlerFailure)
            #expect(entry.metadata["event.name"] == .string(OrderPlaced.eventName))
            #expect(entry.metadata["event.group"] == "billing")
        }

        @Test func aCancellationErrorFromARunningBusHandlerIsAFailure() async throws {
            let logs = InMemoryLogHandler()
            let transport = RecordingTransport()
            let bus = EventBus(transport)
            bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in
                throw CancellationError()
            }

            try await bus.publish(OrderPlaced(orderId: 1))
            try await withLogger(handler: logs) { _ in
                try await runUntilDrained(bus)
            }

            #expect(logs.contains(.error, "Event handler failed"), "Only the bus's own cancellation is shutdown")
            #expect(transport.acknowledged.count == 1)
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
