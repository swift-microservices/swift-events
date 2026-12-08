// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Middleware added by an `if` without `else` in an ``EventMiddlewareBuilder``.
struct OptionalEventMiddleware<Wrapped: EventMiddleware>: EventMiddleware {
    let wrapped: Wrapped?

    func publish(
        _ envelope: EventEnvelope,
        next: (EventEnvelope) async throws -> Void
    ) async throws {
        guard let wrapped else { return try await next(envelope) }
        try await wrapped.publish(envelope, next: next)
    }

    func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: (EventEnvelope, EventContext) async throws -> Void
    ) async throws {
        guard let wrapped else { return try await next(envelope, context) }
        try await wrapped.handle(envelope, context: context, next: next)
    }
}
