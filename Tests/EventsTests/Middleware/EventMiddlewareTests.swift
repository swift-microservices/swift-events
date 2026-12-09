// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Testing

/// Records when it runs, to check a chain's order.
struct TraceMiddleware: EventMiddleware {
    let name: String
    let trace: Recorder<String>

    func publish(_ envelope: EventEnvelope, next: nonisolated(nonsending) (EventEnvelope) async throws -> Void) async throws {
        trace.record("\(name) publish in")
        try await next(envelope)
        trace.record("\(name) publish out")
    }

    func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        trace.record("\(name) handle in")
        try await next(envelope)
        trace.record("\(name) handle out")
    }
}

@Suite(.timeLimit(.minutes(1)))
struct EventMiddlewareTests {
    @Test func theFirstMiddlewareIsOutermost() async throws {
        let trace = Recorder<String>()
        let bus = EventBus(.memory) {
            TraceMiddleware(name: "A", trace: trace)
            TraceMiddleware(name: "B", trace: trace)
        }
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in
            trace.record("handler")
        }

        try await bus.publish(OrderPlaced(orderId: 1))
        try await runUntilDrained(bus)

        #expect(
            await trace.all() == [
                "A publish in", "B publish in", "B publish out", "A publish out",
                "A handle in", "B handle in", "handler", "B handle out", "A handle out",
            ]
        )
    }

    @Test func publishMiddlewareCanChangeTheEnvelope() async throws {
        struct AddTenant: EventMiddleware {
            func publish(_ envelope: EventEnvelope, next: nonisolated(nonsending) (EventEnvelope) async throws -> Void) async throws {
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

        let headers = Recorder<[String: String]>()
        let bus = EventBus(.memory) {
            AddTenant()
        }
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, context in
            headers.record(context.headers)
        }

        try await bus.publish(OrderPlaced(orderId: 1), headers: ["correlation": "abc"])
        try await runUntilDrained(bus)

        #expect(await headers.all() == [["correlation": "abc", "tenant": "acme"]])
    }

    @Test func handleMiddlewareCanChangeWhatTheHandlerSees() async throws {
        struct MarkReplayed: EventMiddleware {
            func publish(_ envelope: EventEnvelope, next: nonisolated(nonsending) (EventEnvelope) async throws -> Void) async throws {
                try await next(envelope)
            }

            func handle(
                _ envelope: EventEnvelope,
                context: EventContext,
                next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
            ) async throws {
                var envelope = envelope
                envelope.headers["replayed"] = "true"
                try await next(envelope)
            }
        }

        struct RecordContextHeaders: EventMiddleware {
            let headers: Recorder<[String: String]>

            func publish(_ envelope: EventEnvelope, next: nonisolated(nonsending) (EventEnvelope) async throws -> Void) async throws {
                try await next(envelope)
            }

            func handle(
                _ envelope: EventEnvelope,
                context: EventContext,
                next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
            ) async throws {
                headers.record(context.headers)
                try await next(envelope)
            }
        }

        let middlewareHeaders = Recorder<[String: String]>()
        let handlerHeaders = Recorder<[String: String]>()
        let bus = EventBus(.memory) {
            MarkReplayed()
            RecordContextHeaders(headers: middlewareHeaders)
        }
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, context in
            handlerHeaders.record(context.headers)
        }

        try await bus.publish(OrderPlaced(orderId: 1))
        try await runUntilDrained(bus)

        #expect(await middlewareHeaders.all() == [["replayed": "true"]], "Later middleware see the change")
        #expect(await handlerHeaders.all() == [["replayed": "true"]], "The handler sees the change")
    }

    @Test func handleMiddlewareSeesHandlerAndDecodingErrors() async throws {
        struct RecordErrors: EventMiddleware {
            let errors: Recorder<String>

            func publish(_ envelope: EventEnvelope, next: nonisolated(nonsending) (EventEnvelope) async throws -> Void) async throws {
                try await next(envelope)
            }

            func handle(
                _ envelope: EventEnvelope,
                context: EventContext,
                next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
            ) async throws {
                do {
                    try await next(envelope)
                } catch {
                    errors.record(String(describing: type(of: error)))
                    throw error
                }
            }
        }

        let errors = Recorder<String>()
        let bus = EventBus(.memory) {
            RecordErrors(errors: errors)
        }
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in throw HandlerFailure() }
        bus.subscribe(to: OrderPlacedWithTextId.self, group: "email") { _, _ in }

        try await bus.publish(OrderPlaced(orderId: 1))
        try await runUntilDrained(bus)

        #expect(await errors.all().sorted() == ["DecodingError", "HandlerFailure"])
    }

    @Test(arguments: [true, false])
    func theBuilderSupportsConditions(isEnabled: Bool) async throws {
        let trace = Recorder<String>()
        let bus = EventBus(.memory) {
            if isEnabled {
                TraceMiddleware(name: "A", trace: trace)
            }
            if isEnabled {
                TraceMiddleware(name: "B", trace: trace)
            } else {
                TraceMiddleware(name: "C", trace: trace)
            }
        }
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }

        try await bus.publish(OrderPlaced(orderId: 1))
        try await runUntilDrained(bus)

        let middlewareThatRan = Set(await trace.all().map { String($0.prefix(1)) })
        #expect(middlewareThatRan == (isEnabled ? ["A", "B"] : ["C"]))
    }
}
