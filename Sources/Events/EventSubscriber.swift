// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A registry of event handlers.
///
/// Modules subscribe through this protocol at setup time, before the bus starts
/// running:
///
/// ```swift
/// func registerHandlers(on events: some EventSubscriber) {
///     events.subscribe(CreateInvoice(invoices: invoices))
/// }
/// ```
///
/// A conforming type, such as a test double, spells the handler closure's
/// isolation as declared; a target that enables the
/// `NonisolatedNonsendingByDefault` upcoming feature can leave it out:
///
/// ```swift
/// func subscribe<E: Event>(
///     to eventType: E.Type,
///     group: String,
///     handler: nonisolated(nonsending) @escaping @Sendable (E, EventContext) async throws -> Void
/// )
/// ```
public protocol EventSubscriber: Sendable {
    /// Subscribes a closure to events of type `eventType` as part of `group`.
    ///
    /// - Parameters:
    ///   - eventType: The event type to handle.
    ///   - group: The subscription group, which receives its own copy of every event.
    ///   - handler: Handles one event.
    func subscribe<E: Event>(
        to eventType: E.Type,
        group: String,
        handler: nonisolated(nonsending) @escaping @Sendable (E, EventContext) async throws -> Void
    )
}

extension EventSubscriber {
    /// Subscribes `handler` to its ``EventHandler/HandledEvent`` as part of its
    /// ``EventHandler/group``.
    public func subscribe<Handler: EventHandler>(_ handler: Handler) {
        subscribe(to: Handler.HandledEvent.self, group: Handler.group) { event, context in
            try await handler.handle(event, context: context)
        }
    }
}
