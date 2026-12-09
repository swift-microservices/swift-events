// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

public import Metrics

/// A middleware that records publishing and handling metrics with
/// swift-metrics.
///
/// | Metric | Type | Dimensions |
/// | --- | --- | --- |
/// | `events.published` | Counter | `event` |
/// | `events.handled` | Counter | `event`, `group`, `outcome` |
/// | `events.handler.duration` | Timer, in seconds | `event`, `group` |
///
/// `outcome` is `success`, `failure` or `decoding_failure`. Only events the
/// transport accepted are counted as published, and handlers interrupted by
/// shutdown aren't recorded.
///
/// ```swift
/// let events = EventBus(.memory) {
///     MetricsEventMiddleware()
/// }
/// ```
public struct MetricsEventMiddleware: EventMiddleware {
    /// `nil` reads `MetricsSystem.factory` at each use, so bootstrapping
    /// metrics after creating the bus still works.
    let factory: (any MetricsFactory)?

    /// Creates the middleware.
    ///
    /// - Parameter factory: Where metrics are recorded. Defaults to `MetricsSystem.factory`.
    public init(factory: (any MetricsFactory)? = nil) {
        self.factory = factory
    }

    public func publish(
        _ envelope: EventEnvelope,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        try await next(envelope)
        Counter(label: "events.published", dimensions: [("event", envelope.name)], factory: resolvedFactory).increment()
    }

    public func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        let start = ContinuousClock.now
        do {
            try await next(envelope)
            record(envelope, context, outcome: "success", duration: .now - start)
        } catch {
            switch error {
            case _ where error.isShutdownInterruption:
                break
            case is DecodingError:
                record(envelope, context, outcome: "decoding_failure", duration: .now - start)
            default:
                record(envelope, context, outcome: "failure", duration: .now - start)
            }
            throw error
        }
    }

    private var resolvedFactory: any MetricsFactory {
        factory ?? MetricsSystem.factory
    }

    private func record(_ envelope: EventEnvelope, _ context: EventContext, outcome: String, duration: Duration) {
        let factory = resolvedFactory
        Counter(
            label: "events.handled",
            dimensions: [("event", envelope.name), ("group", context.group), ("outcome", outcome)],
            factory: factory
        ).increment()
        Timer(
            label: "events.handler.duration",
            dimensions: [("event", envelope.name), ("group", context.group)],
            preferredDisplayUnit: .seconds,
            factory: factory
        ).record(duration: duration)
    }
}
