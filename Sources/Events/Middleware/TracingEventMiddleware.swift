// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Instrumentation
import Tracing

/// A middleware that traces publishing and handling with
/// swift-distributed-tracing.
///
/// Publishing runs in a `send <event>` producer span, whose trace context is
/// written into the event's headers. Handling reads that context back and runs
/// the handler in a `process <event>` consumer span, so the trace of the request
/// that published an event continues into every handler. The spans carry
/// OpenTelemetry's messaging attributes.
///
/// Add it on both the publishing and the handling side. With a broker
/// transport these can be different services, each with its own bus.
///
/// ```swift
/// let events = EventBus(.memory) {
///     TracingEventMiddleware()
/// }
/// ```
public struct TracingEventMiddleware: EventMiddleware {
    /// Creates the middleware.
    public init() {}

    public func publish(
        _ envelope: EventEnvelope,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        try await withSpan("send \(envelope.name)", ofKind: .producer) { span in
            span.updateAttributes { attributes in
                attributes["messaging.operation.type"] = "send"
                attributes["messaging.operation.name"] = "send"
                attributes["messaging.destination.name"] = envelope.name
                attributes["messaging.message.id"] = envelope.id.value
                attributes["messaging.message.conversation_id"] = envelope.correlationId.value
            }

            var envelope = envelope
            InstrumentationSystem.instrument.inject(
                InstrumentationContext.current ?? .topLevel,
                into: &envelope.headers,
                using: HeadersPropagation()
            )
            try await next(envelope)
        }
    }

    public func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        // Each delivery continues the publisher's trace, not the bus's.
        var traceContext = InstrumentationContext.topLevel
        InstrumentationSystem.instrument.extract(envelope.headers, into: &traceContext, using: HeadersPropagation())

        try await withSpan("process \(envelope.name)", context: traceContext, ofKind: .consumer) { span in
            span.updateAttributes { attributes in
                attributes["messaging.operation.type"] = "process"
                attributes["messaging.operation.name"] = "process"
                attributes["messaging.destination.name"] = envelope.name
                attributes["messaging.consumer.group.name"] = context.group
                attributes["messaging.message.id"] = envelope.id.value
                attributes["messaging.message.conversation_id"] = envelope.correlationId.value
            }
            // withSpan records a thrown error and marks the span as failed.
            try await next(envelope)
        }
    }
}
