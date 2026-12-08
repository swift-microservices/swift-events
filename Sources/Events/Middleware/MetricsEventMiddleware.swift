// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

public import Metrics

/// Records publishing and handling metrics with swift-metrics.
///
/// | Metric | Type | Dimensions |
/// |---|---|---|
/// | `events.published` | counter | `event` |
/// | `events.handled` | counter | `event`, `group`, `outcome` |
/// | `events.handler.duration` | timer | `event`, `group` |
///
/// `outcome` is `success`, `failure` or `decoding_failure`. Handlers cancelled
/// by shutdown aren't recorded.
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

    /// - Parameter factory: Where metrics are recorded. Defaults to
    ///   `MetricsSystem.factory`.
    public init(factory: (any MetricsFactory)? = nil) {
        self.factory = factory
    }

    public func publish(
        _ envelope: EventEnvelope,
        next: (EventEnvelope) async throws -> Void
    ) async throws {
        try await next(envelope)
        Counter(label: "events.published", dimensions: [("event", envelope.name)], factory: resolvedFactory)
            .increment()
    }

    public func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: (EventEnvelope, EventContext) async throws -> Void
    ) async throws {
        let start = ContinuousClock.now
        do {
            try await next(envelope, context)
            record(envelope, context, outcome: "success", since: start)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as DecodingError {
            record(envelope, context, outcome: "decoding_failure", since: start)
            throw error
        } catch {
            record(envelope, context, outcome: "failure", since: start)
            throw error
        }
    }

    private var resolvedFactory: any MetricsFactory {
        factory ?? MetricsSystem.factory
    }

    private func record(
        _ envelope: EventEnvelope,
        _ context: EventContext,
        outcome: String,
        since start: ContinuousClock.Instant
    ) {
        let factory = resolvedFactory
        Counter(
            label: "events.handled",
            dimensions: [("event", envelope.name), ("group", context.group), ("outcome", outcome)],
            factory: factory
        ).increment()
        Timer(
            label: "events.handler.duration",
            dimensions: [("event", envelope.name), ("group", context.group)],
            factory: factory
        ).recordNanoseconds(start.duration(to: .now).nanoseconds)
    }
}

extension Duration {
    fileprivate var nanoseconds: Int64 {
        let (seconds, attoseconds) = components
        return seconds * 1_000_000_000 + attoseconds / 1_000_000_000
    }
}
