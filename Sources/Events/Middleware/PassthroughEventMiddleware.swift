// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A middleware that does nothing.
///
/// The bus's default, and what an empty ``EventMiddlewareBuilder`` block builds.
public struct PassthroughEventMiddleware: EventMiddleware {
    /// Creates the middleware.
    public init() {}

    public func publish(
        _ envelope: EventEnvelope,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        try await next(envelope)
    }

    public func handle(
        _ envelope: EventEnvelope,
        context: EventContext,
        next: nonisolated(nonsending) (EventEnvelope) async throws -> Void
    ) async throws {
        try await next(envelope)
    }
}
