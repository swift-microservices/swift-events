// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A carrier of events between publishers and subscription groups, such as a
/// message broker.
///
/// The ``EventBus`` owns everything else: encoding, handler lookup,
/// concurrency, logging, middleware and shutdown. A transport moves
/// ``EventEnvelope`` values, and the bus calls it as follows:
///
/// 1. ``register(_:)`` for each subscription, before the bus runs.
/// 2. ``withDeliveries(_:)`` once, for as long as the bus runs.
/// 3. ``acknowledge(_:)`` after each delivery's handler finishes.
/// 4. ``stop()`` when the bus starts shutting down, which can be before
///    ``withDeliveries(_:)`` calls its body, and before the last
///    acknowledgements while the bus drains.
///
/// ``publish(_:)`` can be called at any time, from any task. A transport that
/// needs a client running for publishing, such as a Kafka producer, leaves
/// that client's lifetime to the application, which runs it in the
/// `ServiceGroup` ahead of the bus.
///
/// See <doc:WritingATransport> for the full contract.
public protocol EventTransport: Sendable {
    /// What the transport needs to acknowledge a delivery, such as a Kafka
    /// offset or a Valkey stream entry ID.
    associatedtype Receipt: Sendable

    /// The deliveries for this process's subscriptions, in arrival order.
    ///
    /// Use `Never` as the failure type when the sequence can't fail.
    associatedtype Deliveries: AsyncSequence<EventDelivery<Receipt>, Deliveries.Failure>

    /// Registers a subscription.
    ///
    /// Called once per subscription, synchronously, before the bus runs.
    /// Record it here, and set up the broker's consumer group in
    /// ``withDeliveries(_:)``.
    func register(_ subscription: EventSubscription)

    /// Sends an event to its subscribers.
    ///
    /// Called at any time, from any task, including by handlers while the bus
    /// drains after ``stop()``. A broker transport keeps publishing until the
    /// application tears its client down.
    func publish(_ envelope: EventEnvelope) async throws

    /// Runs `body` with the deliveries for the registered subscriptions.
    ///
    /// Called once, when the bus starts running. Open the connections and
    /// consumers needed for receiving here, and close them before returning:
    /// `body` returns when the bus has handled every delivery it took, and
    /// acknowledged each one shutdown didn't interrupt.
    ///
    /// Finish the sequence only after ``stop()``, once the deliveries already
    /// received are delivered. Throw from it only when receiving itself fails,
    /// which ends the bus's `run()`: skip a single message that can't be read,
    /// such as an invalid envelope, after logging and acknowledging it.
    func withDeliveries(_ body: nonisolated(nonsending) (Deliveries) async throws -> Void) async throws

    /// Marks a delivery as handled.
    ///
    /// Called once the delivery's handler finished, whether it succeeded or
    /// failed, including for deliveries handled after ``stop()``. Not called
    /// for a delivery whose handler was interrupted by shutdown, so a durable
    /// transport delivers it again. With several handlers running at once,
    /// deliveries can be acknowledged out of order.
    func acknowledge(_ delivery: EventDelivery<Receipt>) async throws

    /// Stops receiving.
    ///
    /// Called when the bus starts shutting down, possibly before
    /// ``withDeliveries(_:)`` calls its body, and possibly more than once: on
    /// graceful shutdown and again on cancellation. It's called synchronously,
    /// from any thread, so it must return quickly without blocking.
    func stop()
}
