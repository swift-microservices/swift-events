// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A handler for one event type, as one subscription group.
///
/// A handler type keeps its group next to its logic, holds its dependencies,
/// and can be tested by calling ``handle(_:context:)`` directly:
///
/// ```swift
/// struct CreateInvoice: EventHandler {
///     static let group = "billing.create-invoice"
///     let invoices: InvoiceService
///
///     func handle(_ event: OrderPlaced, context: EventContext) async throws {
///         try await invoices.create(for: event.orderId)
///     }
/// }
///
/// events.subscribe(CreateInvoice(invoices: invoices))
/// ```
///
/// Actors can conform too, for handlers that keep state between events.
public protocol EventHandler: Sendable {
    /// The event type this handler handles.
    associatedtype HandledEvent: Event

    /// The subscription group.
    ///
    /// Each group receives its own copy of every event. With a broker
    /// transport, the name identifies the group's position in the stream, so
    /// keep it stable.
    static var group: String { get }

    /// Handles one event.
    ///
    /// A thrown error is logged, and the delivery is acknowledged all the same:
    /// the bus doesn't retry it. Handle errors you can recover from inside the
    /// handler. The exception is shutdown: when the bus is cancelled, or a
    /// publish fails with ``EventBusError/Code/stopped`` while it drains, the
    /// delivery is left unacknowledged. A durable transport may deliver an event more than once, for
    /// example after a crash, so make handling idempotent, keyed by
    /// ``EventContext/eventId`` if needed.
    func handle(_ event: HandledEvent, context: EventContext) async throws
}
