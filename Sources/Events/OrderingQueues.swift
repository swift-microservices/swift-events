// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Synchronization

/// Deliveries waiting for an earlier delivery with the same ``OrderingKey`` to
/// be handled.
///
/// A key is claimed while a delivery with it is being handled. The task
/// handling it takes the next waiting delivery when it finishes, and releases
/// the key once none is waiting.
final class OrderingQueues<Delivery: Sendable>: Sendable {
    private struct State {
        var waiting: [OrderingKey: [Delivery]] = [:]
        var count = 0
    }

    private let state = Mutex(State())

    /// The number of deliveries waiting.
    var count: Int { state.withLock { $0.count } }

    /// Claims `key` for `delivery`, or queues `delivery` behind the delivery
    /// holding it.
    ///
    /// - Returns: Whether the caller should handle `delivery` now.
    func claim(_ key: OrderingKey, for delivery: Delivery) -> Bool {
        state.withLock { state in
            guard state.waiting[key] != nil else {
                state.waiting[key] = []
                return true
            }
            state.waiting[key]?.append(delivery)
            state.count += 1
            return false
        }
    }

    /// The next delivery waiting for `key`, or `nil` after releasing the key
    /// when none is.
    func next(for key: OrderingKey) -> Delivery? {
        state.withLock { state in
            guard let next = state.waiting[key]?.first else {
                state.waiting[key] = nil
                return nil
            }
            state.waiting[key]?.removeFirst()
            state.count -= 1
            return next
        }
    }
}
