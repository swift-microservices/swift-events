// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// An event published to one topic: a key that orders it and an encoded payload.
///
/// An event carries bytes, and nothing in this library reads them. The publisher encodes its own
/// model into `value`, and each handler decodes it. Both are arrays of bytes, which is what
/// serializers produce and what brokers' clients take, so an event crosses the library without a
/// copy.
///
/// ```swift
/// let loanID = loanEvent.loanID.uuidString.lowercased()
/// let event = Event(key: Array(loanID.utf8), value: try loanEvent.serializedBytes())
/// ```
///
/// An event names no topic, partition or offset: a publisher is bound to its topic when it is
/// built, and where an event sits in that topic is the driver's own business.
public struct Event: Sendable, Hashable {
    /// The key that orders this event among others.
    ///
    /// Events with the same key reach each handler in the order they were published. The key is
    /// usually the id of the resource the event is about. An empty key asks for no ordering.
    public var key: [UInt8]

    /// The event's encoded payload.
    public var value: [UInt8]

    /// Creates an event with a key and a payload.
    ///
    /// - Parameters:
    ///   - key: The key that orders this event among others, or empty for no ordering.
    ///   - value: The event's encoded payload.
    public init(key: [UInt8], value: [UInt8]) {
        self.key = key
        self.value = value
    }
}
