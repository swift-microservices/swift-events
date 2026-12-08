// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Publishes events.
///
/// Use cases depend on this instead of on
/// `EventBus<Transport>`, so the transport type doesn't leak into modules.
///
/// ```swift
/// struct PlaceOrder {
///     let events: any EventPublisher
/// }
/// ```
public protocol EventPublisher: Sendable {
    func publish<E: Event>(_ event: E, headers: [String: String]) async throws
}

extension EventPublisher {
    public func publish<E: Event>(_ event: E) async throws {
        try await publish(event, headers: [:])
    }
}
