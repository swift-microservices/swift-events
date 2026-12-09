// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A result builder that combines middleware into the chain passed to
/// ``EventBus/init(_:options:middleware:)``.
///
/// The first middleware listed is the outermost. `if`, `if`/`else` and
/// `switch` work inside the block, and an empty block adds no middleware.
@resultBuilder
public enum EventMiddlewareBuilder {
    /// Builds an empty block: no middleware.
    public static func buildBlock() -> PassthroughEventMiddleware {
        PassthroughEventMiddleware()
    }

    /// Builds a block's first middleware.
    public static func buildPartialBlock<Middleware: EventMiddleware>(first: Middleware) -> Middleware {
        first
    }

    /// Runs the middleware built so far around the next one.
    public static func buildPartialBlock<Outer: EventMiddleware, Inner: EventMiddleware>(
        accumulated outer: Outer,
        next inner: Inner
    ) -> some EventMiddleware {
        EventMiddlewareChain(outer: outer, inner: inner)
    }

    /// Builds the middleware of an `if` without `else`.
    public static func buildOptional<Middleware: EventMiddleware>(_ middleware: Middleware?) -> some EventMiddleware {
        OptionalEventMiddleware(wrapped: middleware)
    }

    /// Builds the middleware of an `if` branch or a `switch` case.
    public static func buildEither<First: EventMiddleware, Second: EventMiddleware>(
        first middleware: First
    ) -> ConditionalEventMiddleware<First, Second> {
        ConditionalEventMiddleware(branch: .first(middleware))
    }

    /// Builds the middleware of an `else` branch or a later `switch` case.
    public static func buildEither<First: EventMiddleware, Second: EventMiddleware>(
        second middleware: Second
    ) -> ConditionalEventMiddleware<First, Second> {
        ConditionalEventMiddleware(branch: .second(middleware))
    }
}
