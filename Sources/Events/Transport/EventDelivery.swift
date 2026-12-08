// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// One event delivered to one subscription group.
public struct EventDelivery<Receipt: Sendable>: Sendable {
    /// What the transport needs to acknowledge this delivery.
    ///
    /// Such as a Kafka offset or a Valkey stream entry ID. Handlers never see it.
    public let receipt: Receipt
    public let group: String
    public let envelope: EventEnvelope

    public init(receipt: Receipt, group: String, envelope: EventEnvelope) {
        self.receipt = receipt
        self.group = group
        self.envelope = envelope
    }
}

extension EventDelivery where Receipt == Void {
    /// A delivery for a transport that has nothing to acknowledge.
    public init(group: String, envelope: EventEnvelope) {
        self.init(receipt: (), group: group, envelope: envelope)
    }
}
