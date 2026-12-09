// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// The middleware an `if` without `else` adds in an ``EventMiddlewareBuilder``.
struct OptionalEventMiddleware<Wrapped: EventMiddleware>: EventMiddleware {
    let wrapped: Wrapped?

    func publish(
        _ envelope: EventEnvelope,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        if let wrapped {
            try await wrapped.publish(envelope, next: next)
        } else {
            try await next(envelope)
        }
    }

    func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        if let wrapped {
            try await wrapped.handle(envelope, context: context, next: next)
        } else {
            try await next(envelope)
        }
    }
}
