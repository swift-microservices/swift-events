// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Logging
public import ServiceLifecycle

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

/// Publishes events and runs the handlers subscribed to them.
///
/// ```swift
/// let events = EventBus(.memory)
///
/// events.subscribe(CreateInvoice(invoices: invoices))
///
/// try await events.publish(OrderPlaced(orderId: id))
///
/// let services = ServiceGroup(services: [events, app], gracefulShutdownSignals: [.sigterm], logger: logger)
/// ```
///
/// Handler failures are logged, not retried. Whether an event survives a
/// crash depends on the transport: ``MemoryTransport`` keeps nothing.
///
/// ## Middleware
///
/// Middleware wraps every publish and every handled delivery. Add
/// ``TracingEventMiddleware`` and ``MetricsEventMiddleware``, or write your own
/// ``EventMiddleware``:
///
/// ```swift
/// let events = EventBus(.memory) {
///     TracingEventMiddleware()
///     MetricsEventMiddleware()
/// }
/// ```
///
/// ## Logging
///
/// The bus logs through the task-local `Logger.current`, so bind your logger
/// with `withLogger(_:_:)` around the `ServiceGroup`. Each handler runs in a
/// `withLogger(mergingMetadata:_:)` scope: `Logger.current` inside a handler,
/// and in anything it calls, carries `event.id`, `event.correlation_id`,
/// `event.name` and `event.group`.
///
/// ## Shutdown
///
/// On graceful shutdown the bus stops the transport's deliveries, then handles
/// the ones it already received. A handler that publishes during that drain
/// gets ``EventBusError/Code/stopped`` and its event is dropped. Cancelling the
/// bus instead cancels running handlers and skips the rest; their deliveries
/// aren't acknowledged.
public struct EventBus<Transport: EventTransport>: Service, EventPublisher, EventSubscriber {
    let transport: Transport
    let options: EventBusOptions
    let middleware: any EventMiddleware
    let registry = EventRegistry()
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    /// Creates a bus on `transport`.
    ///
    /// - Parameters:
    ///   - transport: Moves events between publishers and handlers.
    ///   - options: Handler concurrency.
    ///   - middleware: Wraps every publish and every handled delivery. The
    ///     first middleware listed is the outermost.
    public init(
        _ transport: Transport,
        options: EventBusOptions = .init(),
        @EventMiddlewareBuilder middleware: () -> some EventMiddleware = { PassthroughEventMiddleware() }
    ) {
        self.transport = transport
        self.options = options
        self.middleware = middleware()
    }

    // MARK: Subscribe

    /// Subscribe a closure to an event as part of `group`.
    ///
    /// For handlers with
    /// dependencies or state, conform a type to ``EventHandler`` and use
    /// ``EventSubscriber/subscribe(_:)`` instead.
    ///
    /// Each group receives every event once. Must be called before the bus
    /// starts running; subscribing the same event and group twice is a
    /// programmer error.
    public func subscribe<E: Event>(
        to: E.Type,
        group: String,
        handler: @escaping @Sendable (E, EventContext) async throws -> Void
    ) {
        let key = EventSubscriptionKey(eventName: E.eventName, group: group)
        registry.register(key) { envelope, context in
            let event = try decoder.decode(E.self, from: envelope.payload)
            try await handler(event, context)
        }
        transport.registerSubscription(key)
    }

    // MARK: Publish

    /// Publish an event to every subscribed group.
    ///
    /// Returns once the transport has accepted the event, not once handlers
    /// ran. Events with no subscribers are dropped.
    ///
    /// Called from a handler, or from anything it calls, the new event joins
    /// the handled event's flow: it inherits its ``EventEnvelope/correlationId``
    /// and records it as its ``EventEnvelope/causationId``. Otherwise the event
    /// starts a new flow.
    ///
    /// Throws ``EventBusError/Code/stopped`` once the bus is shutting down,
    /// including when called from a handler while the bus drains.
    public func publish<E: Event>(_ event: E, headers: [String: String]) async throws {
        let cause = HandlingScope.envelope
        let envelope = EventEnvelope(
            name: E.eventName,
            source: options.source,
            correlationId: cause?.correlationId,
            causationId: cause?.id,
            partitionKey: event.partitionKey,
            headers: headers,
            payload: try encoder.encode(event)
        )
        let transport = self.transport
        try await middleware.publish(envelope) { envelope in
            try await transport.publish(envelope)
        }
    }

    // MARK: Run

    /// Handles deliveries until the bus shuts down.
    ///
    /// The transport's deliveries are consumed inside one structured scope:
    /// the transport's receiving side, every handler and every acknowledgement
    /// finish before `run()` returns. Graceful shutdown handles the deliveries
    /// already received; cancellation cancels running handlers and skips the
    /// rest.
    public func run() async throws {
        registry.close()
        let transport = self.transport

        try await transport.withDeliveries { deliveries in
            try await withTaskCancellationOrGracefulShutdownHandler {
                try await consume(deliveries)
            } onCancelOrGracefulShutdown: {
                transport.stop()
            }
        }
    }

    /// Processes deliveries concurrently, at most `maxConcurrentHandlers` at a
    /// time, until the sequence finishes.
    ///
    /// Returns after every started delivery has been processed. If the
    /// sequence throws, running handlers are cancelled and the error is
    /// rethrown.
    private func consume(_ deliveries: Transport.Deliveries) async throws {
        let limit = options.maxConcurrentHandlers

        try await withThrowingTaskGroup(of: Void.self) { group in
            var running = 0
            for try await delivery in deliveries {
                if running == limit {
                    // Wait for a handler slot before taking the next delivery,
                    // so a slow handler slows down consumption instead of
                    // piling up tasks.
                    _ = try await group.next()
                    running -= 1
                }
                group.addTask(name: "process \(delivery.envelope.name) -> \(delivery.group)") {
                    await process(delivery)
                }
                running += 1
            }
            // Leaving the group waits for the handlers still running.
        }
    }

    /// Runs the handler for one delivery, then acknowledges it.
    private func process(_ delivery: EventDelivery<Transport.Receipt>) async {
        let envelope = delivery.envelope
        let metadata: Logger.Metadata = [
            "event.id": .string(envelope.id.value),
            "event.correlation_id": .string(envelope.correlationId.value),
            "event.name": .string(envelope.name),
            "event.group": .string(delivery.group),
        ]

        await withLogger(mergingMetadata: metadata) { logger in
            await HandlingScope.$envelope.withValue(envelope) {
                await handle(delivery, logger: logger)
            }

            // A cancelled handler may not have finished; leave the delivery
            // unacknowledged so a durable transport delivers it again.
            guard !Task.isCancelled else { return }
            do {
                try await transport.acknowledge(delivery)
            } catch {
                logger.error("Failed to acknowledge delivery", error: error)
            }
        }
    }

    /// Runs the handler for one delivery through the middleware, logging how
    /// it failed.
    private func handle(_ delivery: EventDelivery<Transport.Receipt>, logger: Logger) async {
        let envelope = delivery.envelope
        let key = EventSubscriptionKey(eventName: envelope.name, group: delivery.group)
        guard let handler = registry.handler(for: key) else {
            logger.warning("No handler registered for delivery")
            return
        }

        let context = EventContext(
            eventId: envelope.id,
            eventName: envelope.name,
            source: envelope.source,
            group: delivery.group,
            publishedAt: envelope.publishedAt,
            correlationId: envelope.correlationId,
            causationId: envelope.causationId,
            partitionKey: envelope.partitionKey,
            headers: envelope.headers
        )

        do {
            try await middleware.handle(envelope, context: context) { envelope, context in
                try await handler(envelope, context)
            }
        } catch is CancellationError {
            // Shutdown, not a handler failure.
        } catch let error as DecodingError {
            logger.error("Failed to decode event payload", error: error)
        } catch {
            logger.error("Event handler failed", error: error)
        }
    }
}
