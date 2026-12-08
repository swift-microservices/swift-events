// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Moves events between publishers and subscription groups.
///
/// The ``EventBus`` owns everything else: encoding, handler lookup,
/// concurrency, logging, tracing, metrics and shutdown.
///
/// The bus uses a transport in this order:
///
/// 1. ``registerSubscription(_:)`` for each subscription, before it runs.
/// 2. ``withDeliveries(_:)`` once, for as long as the bus runs. Open the
///    connections and consumers you need for receiving inside this call, and
///    close them before it returns.
/// 3. ``acknowledge(_:)`` after each delivery's handler finished, whether it
///    succeeded or failed. Not called for deliveries whose handler was
///    cancelled, so a durable transport delivers those again.
/// 4. ``stop()`` when the bus shuts down.
///
/// ``publish(_:)`` can be called at any time, from any task.
public protocol EventTransport: Sendable {
    /// What the transport needs to acknowledge a delivery.
    associatedtype Receipt: Sendable
    /// Deliveries in arrival order. Use `Never` as the failure type when the
    /// sequence can't fail.
    associatedtype Deliveries: AsyncSequence<EventDelivery<Receipt>, Deliveries.Failure>

    /// Called for each subscription before the bus starts running.
    func registerSubscription(_ key: EventSubscriptionKey)

    /// Hand an event to every group subscribed to its name.
    func publish(_ envelope: EventEnvelope) async throws

    /// Runs `body` with the stream of deliveries. Called once, when the bus
    /// starts running, and returns when the bus has finished handling them.
    func withDeliveries(_ body: (Deliveries) async throws -> Void) async throws

    /// Marks a delivery as handled.
    ///
    /// With more than one concurrent handler, deliveries can be acknowledged
    /// out of order.
    func acknowledge(_ delivery: EventDelivery<Receipt>) async throws

    /// Stop delivering. ``Deliveries`` finishes after the deliveries already
    /// received, so the bus can drain them.
    func stop()
}
