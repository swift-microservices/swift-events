// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Builds the middleware chain passed to ``EventBus/init(_:options:middleware:)``.
///
/// Supports `if`, `if`/`else` and `switch`. The first middleware listed is the
/// outermost.
@resultBuilder
public enum EventMiddlewareBuilder {
    public static func buildBlock() -> PassthroughEventMiddleware {
        PassthroughEventMiddleware()
    }

    public static func buildPartialBlock<Middleware: EventMiddleware>(first: Middleware) -> Middleware {
        first
    }

    public static func buildPartialBlock<Outer: EventMiddleware, Inner: EventMiddleware>(
        accumulated outer: Outer,
        next inner: Inner
    ) -> some EventMiddleware {
        EventMiddlewareChain(outer: outer, inner: inner)
    }

    public static func buildOptional<Middleware: EventMiddleware>(_ middleware: Middleware?) -> some EventMiddleware {
        OptionalEventMiddleware(wrapped: middleware)
    }

    public static func buildEither<First: EventMiddleware, Second: EventMiddleware>(
        first middleware: First
    ) -> ConditionalEventMiddleware<First, Second> {
        ConditionalEventMiddleware(branch: .first(middleware))
    }

    public static func buildEither<First: EventMiddleware, Second: EventMiddleware>(
        second middleware: Second
    ) -> ConditionalEventMiddleware<First, Second> {
        ConditionalEventMiddleware(branch: .second(middleware))
    }
}
