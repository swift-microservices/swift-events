// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Runs `outer` around `inner`.
struct EventMiddlewareChain<Outer: EventMiddleware, Inner: EventMiddleware>: EventMiddleware {
    let outer: Outer
    let inner: Inner

    func publish(
        _ envelope: EventEnvelope,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        try await outer.publish(envelope) { envelope in
            try await inner.publish(envelope, next: next)
        }
    }

    func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        try await outer.handle(envelope, context: context) { envelope in
            try await inner.handle(envelope, context: EventContext(envelope: envelope, group: context.group), next: next)
        }
    }
}
