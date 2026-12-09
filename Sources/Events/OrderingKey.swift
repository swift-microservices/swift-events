// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// What deliveries that must be handled in order share: their subscription
/// group and their event's partition key.
struct OrderingKey: Hashable, Sendable {
    let group: String
    let partitionKey: String

    /// The delivery's key, or `nil` when its event has no partition key.
    init?<Receipt>(_ delivery: EventDelivery<Receipt>) {
        guard let partitionKey = delivery.envelope.partitionKey else { return nil }
        self.group = delivery.group
        self.partitionKey = partitionKey
    }
}
