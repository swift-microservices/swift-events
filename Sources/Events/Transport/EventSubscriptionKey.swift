// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// One subscription: an event name and the group handling it.
///
/// Every (event, group) pair receives its own copy of each event.
public struct EventSubscriptionKey: Sendable, Hashable {
    public let eventName: String
    public let group: String

    public init(eventName: String, group: String) {
        self.eventName = eventName
        self.group = group
    }
}
