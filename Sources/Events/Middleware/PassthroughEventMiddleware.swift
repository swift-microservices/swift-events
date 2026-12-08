// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Middleware that does nothing.
///
/// The bus's default.
public struct PassthroughEventMiddleware: EventMiddleware {
    public init() {}
}
