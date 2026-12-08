// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import InMemoryTracing
import Testing
import Tracing

@Suite(.timeLimit(.minutes(1)))
struct TracingEventMiddlewareTests {
    @Test func theHandlerSpanContinuesThePublishTrace() async throws {
        let tracer = InMemoryTracer()
        let bus = EventBus(.memory) {
            TracingEventMiddleware()
        }
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }

        try await withTracer(tracer) {
            try await bus.publish(OrderPlaced(orderId: 1))
            try await runUntilDrained(bus)
        }

        let spans = tracer.finishedSpans
        let publish = try #require(spans.first { $0.operationName == "publish \(OrderPlaced.eventName)" })
        let process = try #require(spans.first { $0.operationName == "process \(OrderPlaced.eventName)" })
        #expect(publish.kind == .producer)
        #expect(process.kind == .consumer)
        #expect(process.traceID == publish.traceID)
        #expect(process.parentSpanID == publish.spanID)
    }

    @Test func nothingIsTracedWithoutTheMiddleware() async throws {
        let tracer = InMemoryTracer()
        let bus = makeBus()
        bus.subscribe(to: OrderPlaced.self, group: "billing") { _, _ in }

        try await withTracer(tracer) {
            try await bus.publish(OrderPlaced(orderId: 1))
            try await runUntilDrained(bus)
        }

        #expect(tracer.finishedSpans.isEmpty)
    }
}
