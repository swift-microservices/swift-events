// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events

struct OrderPlaced: Event, Equatable {
    static let eventName = "orders.order-placed.v1"
    let orderId: Int
}

struct OrderShipped: Event {
    static let eventName = "orders.order-shipped.v1"
    let orderId: Int

    var partitionKey: String? { "order-\(orderId)" }
}

struct InvoiceCreated: Event {
    static let eventName = "billing.invoice-created.v1"
    let orderId: Int
}

struct UserRegistered: Event {
    static let eventName = "users.user-registered.v1"
    let email: String
}

/// An event named like `OrderPlaced`, with an incompatible payload.
///
/// Decoding an `OrderPlaced` payload as this type fails.
struct OrderPlacedWithTextId: Event {
    static let eventName = OrderPlaced.eventName
    let orderId: String
}

struct HandlerFailure: Error {}
