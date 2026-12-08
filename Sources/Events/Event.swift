// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// An event that can be published on an ``EventBus``.
///
/// `eventName` is the event's identity on the wire. Keep it stable and put a
/// version in it, so the payload can change shape later:
///
/// ```swift
/// struct OrderPlaced: Event {
///     static let eventName = "orders.order-placed.v1"
///     let orderId: UUID
///
///     var partitionKey: String? { orderId.uuidString }
/// }
/// ```
public protocol Event: Codable, Sendable {
    static var eventName: String { get }

    /// Groups events that must stay in order, such as all events about one
    /// order. Transports that partition, like Kafka, use it to choose the
    /// partition. `nil` by default, meaning no ordering is needed.
    var partitionKey: String? { get }
}

extension Event {
    public var partitionKey: String? { nil }
}
