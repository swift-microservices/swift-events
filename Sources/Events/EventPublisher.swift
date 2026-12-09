// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A publisher of events.
///
/// Use cases depend on this protocol instead of on `EventBus<Transport>`, so the
/// transport type doesn't leak into modules:
///
/// ```swift
/// struct PlaceOrder {
///     let events: any EventPublisher
/// }
/// ```
public protocol EventPublisher: Sendable {
    /// Publishes an event to every group subscribed to it.
    ///
    /// Returns once the transport has accepted the event, without waiting for
    /// handlers to run. Called from a handler, or from anything it calls, the new event
    /// joins the handled event's flow: it inherits its correlation ID and names
    /// it as its cause. Otherwise the event starts a new flow.
    ///
    /// - Parameters:
    ///   - event: The event to publish.
    ///   - headers: Free-form metadata to send with the event.
    func publish<E: Event>(_ event: E, headers: [String: String]) async throws
}

extension EventPublisher {
    /// Publishes an event to every group subscribed to it, without headers.
    public func publish<E: Event>(_ event: E) async throws {
        try await publish(event, headers: [:])
    }
}
