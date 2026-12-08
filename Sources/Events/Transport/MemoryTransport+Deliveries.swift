// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

extension MemoryTransport {
    /// Expands each buffered event into one delivery per subscribed group.
    public struct Deliveries: AsyncSequence, Sendable {
        let events: AsyncStream<PendingEvent>

        public func makeAsyncIterator() -> Iterator {
            Iterator(events: events.makeAsyncIterator())
        }

        public struct Iterator: AsyncIteratorProtocol {
            var events: AsyncStream<PendingEvent>.Iterator
            /// Deliveries of the current event not yet returned, last first.
            var pending: [EventDelivery<Void>] = []

            public mutating func next(
                isolation actor: isolated (any Actor)?
            ) async -> EventDelivery<Void>? {
                if pending.isEmpty {
                    guard let event = await events.next(isolation: actor) else { return nil }
                    pending = event.groups.reversed().map {
                        EventDelivery(group: $0, envelope: event.envelope)
                    }
                }
                return pending.popLast()
            }

            public mutating func next() async -> EventDelivery<Void>? {
                await next(isolation: nil)
            }
        }
    }
}
