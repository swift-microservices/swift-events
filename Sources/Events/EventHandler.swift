// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Handles one event type as one subscription group.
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
    associatedtype HandledEvent: Event

    /// The subscription group. Each group receives its own copy of every
    /// event, and with a broker transport the name identifies the group's
    /// position in the stream, so keep it stable.
    static var group: String { get }

    /// Handles one event. A thrown error marks the delivery as failed.
    func handle(_ event: HandledEvent, context: EventContext) async throws
}
