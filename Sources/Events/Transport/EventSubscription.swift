// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A subscription group's interest in one event.
///
/// Each subscription receives its own copy of every event with its name. The
/// bus hands each one to its transport with ``EventTransport/register(_:)``
/// before it starts running.
public struct EventSubscription: Sendable, Hashable {
    /// The subscribed event's ``Event/eventName``.
    public let eventName: String

    /// The subscription group.
    public let group: String

    /// Creates a subscription of `group` to the event named `eventName`.
    public init(eventName: String, group: String) {
        self.eventName = eventName
        self.group = group
    }
}
