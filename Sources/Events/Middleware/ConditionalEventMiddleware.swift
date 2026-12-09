// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// The middleware an `if`/`else` or `switch` adds in an ``EventMiddlewareBuilder``.
///
/// You don't create this type yourself: the builder does, so each branch can
/// hold a different middleware type.
public struct ConditionalEventMiddleware<First: EventMiddleware, Second: EventMiddleware>: EventMiddleware {
    enum Branch: Sendable {
        case first(First)
        case second(Second)
    }

    let branch: Branch

    public func publish(
        _ envelope: EventEnvelope,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        switch branch {
        case .first(let middleware): try await middleware.publish(envelope, next: next)
        case .second(let middleware): try await middleware.publish(envelope, next: next)
        }
    }

    public func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        switch branch {
        case .first(let middleware): try await middleware.handle(envelope, context: context, next: next)
        case .second(let middleware): try await middleware.handle(envelope, context: context, next: next)
        }
    }
}
