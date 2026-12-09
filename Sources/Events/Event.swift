// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// An event that can be published on an ``EventBus``.
///
/// An event is a `Codable` value. The bus encodes it as JSON, with dates as
/// RFC 3339 text, so consumers in any language can read it. Dates keep
/// millisecond precision, so a handler may receive a `Date` slightly earlier
/// than the one published. `eventName` is the
/// event's identity on the wire: keep it stable, and put a version in it so the
/// payload can change shape later.
///
/// ```swift
/// struct OrderShipped: Event {
///     static let eventName = "orders.order-shipped.v1"
///     let orderId: UUID
///
///     var partitionKey: String? { orderId.uuidString }
/// }
/// ```
public protocol Event: Codable, Sendable {
    /// The event's name on the wire, such as `orders.order-placed.v1`.
    static var eventName: String { get }

    /// The key that keeps related events in order, such as the ID of the entity
    /// the event is about.
    ///
    /// Each subscription group handles events with the same key one at a time,
    /// in the order the transport delivers them, and transports that partition,
    /// such as Kafka, keep them in one partition. `nil`, the default, means the
    /// event needs no ordering.
    var partitionKey: String? { get }
}

extension Event {
    public var partitionKey: String? { nil }
}
