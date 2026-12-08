// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Registers event handlers.
///
/// Modules subscribe through this at setup time,
/// before the bus starts running.
///
/// ```swift
/// func registerHandlers(on events: some EventSubscriber) {
///     events.subscribe(CreateInvoice(invoices: invoices))
/// }
/// ```
public protocol EventSubscriber: Sendable {
    /// Subscribes `handler` to events of type `E` as part of `group`.
    func subscribe<E: Event>(
        to: E.Type,
        group: String,
        handler: @escaping @Sendable (E, EventContext) async throws -> Void
    )
}

extension EventSubscriber {
    /// Subscribes `handler` to its ``EventHandler/HandledEvent`` as part of
    /// its ``EventHandler/group``.
    public func subscribe<Handler: EventHandler>(_ handler: Handler) {
        subscribe(to: Handler.HandledEvent.self, group: Handler.group) { event, context in
            try await handler.handle(event, context: context)
        }
    }
}
