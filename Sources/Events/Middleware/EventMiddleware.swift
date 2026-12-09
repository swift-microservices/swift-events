// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A wrapper around publishing and handling events, for cross-cutting concerns
/// such as tracing, metrics or headers.
///
/// Add middleware when creating the bus. The first one listed is the outermost:
/// it runs first on the way in and last on the way out.
///
/// ```swift
/// let events = EventBus(.memory) {
///     TracingEventMiddleware()
///     MetricsEventMiddleware()
/// }
/// ```
///
/// A middleware implements both requirements, passing through the side it
/// doesn't need. Spell the `next` closures' isolation as below; a target that
/// enables the `NonisolatedNonsendingByDefault` upcoming feature can leave it
/// out.
///
/// ```swift
/// struct TenantMiddleware: EventMiddleware {
///     func publish(
///         _ envelope: EventEnvelope,
///         next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
///     ) async throws {
///         var envelope = envelope
///         envelope.headers["tenant"] = Tenant.current.id
///         try await next(envelope)
///     }
///
///     func handle(
///         _ envelope: EventEnvelope,
///         context: EventContext,
///         next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
///     ) async throws {
///         try await next(envelope)
///     }
/// }
/// ```
public protocol EventMiddleware: Sendable {
    /// Wraps publishing one event.
    ///
    /// Call `next` to continue towards the transport, optionally with a changed
    /// envelope, such as one with an extra header.
    func publish(
        _ envelope: EventEnvelope,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws

    /// Wraps handling one delivery.
    ///
    /// Call `next` to decode the event and run the subscribed handler. `context`
    /// describes `envelope`; the next middleware and the handler get a context
    /// built from the envelope you pass, so change the envelope to change what
    /// they see.
    ///
    /// Errors thrown by `next` include `DecodingError` when the payload doesn't
    /// decode. An error thrown once the bus is cancelled, or
    /// ``EventBusError/Code/stopped`` from a publish during shutdown, means
    /// shutdown interrupted the handler: the bus leaves that delivery
    /// unacknowledged rather than counting it as a failure.
    func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws
}
