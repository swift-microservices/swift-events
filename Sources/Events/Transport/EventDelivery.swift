// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// One event delivered to one subscription group.
public struct EventDelivery<Receipt: Sendable>: Sendable {
    /// What the transport needs to acknowledge this delivery.
    ///
    /// Such as a Kafka offset or a Valkey stream entry ID. Handlers never see it.
    public let receipt: Receipt

    /// The subscription group receiving the event.
    public let group: String

    /// The event.
    public let envelope: EventEnvelope

    /// Creates a delivery of `envelope` to `group`.
    public init(receipt: Receipt, group: String, envelope: EventEnvelope) {
        self.receipt = receipt
        self.group = group
        self.envelope = envelope
    }
}

extension EventDelivery where Receipt == Void {
    /// Creates a delivery for a transport that has nothing to acknowledge.
    public init(group: String, envelope: EventEnvelope) {
        self.init(receipt: (), group: group, envelope: envelope)
    }
}
