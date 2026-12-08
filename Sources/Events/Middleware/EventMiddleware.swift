// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Wraps publishing and handling events, for cross-cutting concerns such as
/// tracing, metrics or header propagation.
///
/// Add middleware when creating the bus. The first one listed is the
/// outermost: it runs first on the way in and last on the way out.
///
/// ```swift
/// let events = EventBus(.memory) {
///     TracingEventMiddleware()
///     MetricsEventMiddleware()
/// }
/// ```
///
/// Both requirements pass straight through by default, so a middleware only
/// implements the side it needs.
public protocol EventMiddleware: Sendable {
    /// Wraps publishing one event.
    ///
    /// Call `next` to continue towards the transport, optionally with a changed
    /// envelope, such as one with extra headers.
    func publish(
        _ envelope: EventEnvelope,
        next: (EventEnvelope) async throws -> Void
    ) async throws

    /// Wraps handling one delivery.
    ///
    /// `next` decodes the event and runs the subscribed handler. Errors it
    /// throws include `DecodingError` when the payload doesn't decode, and
    /// `CancellationError` when the bus is cancelled.
    func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: (EventEnvelope, EventContext) async throws -> Void
    ) async throws
}

extension EventMiddleware {
    public func publish(
        _ envelope: EventEnvelope,
        next: (EventEnvelope) async throws -> Void
    ) async throws {
        try await next(envelope)
    }

    public func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: (EventEnvelope, EventContext) async throws -> Void
    ) async throws {
        try await next(envelope, context)
    }
}
