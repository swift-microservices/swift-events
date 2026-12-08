// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Middleware added by an `if`/`else` or `switch` in an ``EventMiddlewareBuilder``.
public struct ConditionalEventMiddleware<First: EventMiddleware, Second: EventMiddleware>: EventMiddleware {
    enum Branch: Sendable {
        case first(First)
        case second(Second)
    }

    let branch: Branch

    public func publish(
        _ envelope: EventEnvelope,
        next: (EventEnvelope) async throws -> Void
    ) async throws {
        switch branch {
        case .first(let middleware): try await middleware.publish(envelope, next: next)
        case .second(let middleware): try await middleware.publish(envelope, next: next)
        }
    }

    public func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: (EventEnvelope, EventContext) async throws -> Void
    ) async throws {
        switch branch {
        case .first(let middleware): try await middleware.handle(envelope, context: context, next: next)
        case .second(let middleware): try await middleware.handle(envelope, context: context, next: next)
        }
    }
}
