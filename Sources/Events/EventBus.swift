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

/// An event bus: it publishes events and runs the handlers subscribed to them.
///
/// Subscribe handlers before the bus runs, publish from anywhere, and run the
/// bus as a `Service` in a `ServiceGroup`, listed before the services that
/// publish so they stop first:
///
/// ```swift
/// let events = EventBus(.memory) {
///     TracingEventMiddleware()
///     MetricsEventMiddleware()
/// }
/// events.subscribe(CreateInvoice(invoices: invoices))
///
/// let services = ServiceGroup(services: [events, app], gracefulShutdownSignals: [.sigterm], logger: logger)
/// try await services.run()
/// ```
///
/// The bus runs up to ``EventBusOptions/maxConcurrentHandlers`` handlers at once.
/// Each subscription group handles events that share a ``Event/partitionKey``
/// one at a time, in the order the transport delivers them. A failing handler
/// is logged, not retried.
///
/// The bus logs through the task-local `Logger.current`, so bind your logger
/// with `withLogger(_:_:)` around the `ServiceGroup`. Each handler runs in a
/// `withLogger(mergingMetadata:_:)` scope, so `Logger.current` inside a handler,
/// and in anything it calls, carries `event.id`, `event.correlation_id`,
/// `event.name` and `event.group`.
///
/// On graceful shutdown the bus stops the transport receiving, then handles
/// the deliveries it already took. Cancelling the bus instead cancels running
/// handlers and handles nothing more; their deliveries aren't acknowledged, so
/// a durable transport delivers them again.
public struct EventBus<Transport: EventTransport>: Service, EventPublisher, EventSubscriber {
    let transport: Transport
    let options: EventBusOptions
    let middleware: any EventMiddleware
    let registry = EventRegistry()
    private let encoder = JSONEncoder.eventPayloads()
    private let decoder = JSONDecoder.eventPayloads()

    /// Creates a bus on a transport.
    ///
    /// - Parameters:
    ///   - transport: Carries events between publishers and handlers, such as ``EventTransport/memory``.
    ///   - options: Handler concurrency and the source written to each event.
    ///   - middleware: Wraps every publish and every handled delivery. The first middleware listed is the outermost.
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

    /// Subscribes a closure to events of type `eventType` as part of `group`.
    ///
    /// For a handler with dependencies or state, conform a type to
    /// ``EventHandler`` and use ``EventSubscriber/subscribe(_:)`` instead.
    ///
    /// - Precondition: The bus isn't running yet, and `group` isn't already
    ///   subscribed to the event.
    public func subscribe<E: Event>(
        to eventType: E.Type,
        group: String,
        handler: nonisolated(nonsending) @escaping @Sendable (E, EventContext) async throws -> Void
    ) {
        let subscription = EventSubscription(eventName: E.eventName, group: group)
        registry.register(subscription) { envelope, context in
            let event = try decoder.decode(E.self, from: envelope.payload)
            try await handler(event, context)
        }
        transport.register(subscription)
    }

    // MARK: Publish

    /// Publishes an event to every group subscribed to it.
    ///
    /// Returns once the transport has accepted the event, without waiting for
    /// handlers to run. Called from a handler, or from anything it calls, the new event
    /// joins the handled event's flow: it inherits its correlation ID and names
    /// it as its cause. Otherwise the event starts a new flow.
    ///
    /// - Parameters:
    ///   - event: The event to publish.
    ///   - headers: Free-form metadata to send with the event.
    /// - Throws: An `EncodingError` when the event doesn't encode, or the
    ///   transport's error, such as ``EventBusError/Code/bufferFull`` from
    ///   ``MemoryTransport``.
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
        try await middleware.publish(envelope, next: transport.publish)
    }

    // MARK: Run

    /// Handles deliveries until the bus shuts down.
    ///
    /// The transport's receiving side, every handler and every acknowledgement
    /// finish before `run()` returns.
    ///
    /// - Throws: The transport's error when receiving fails.
    public func run() async throws {
        registry.close()
        try await withTaskCancellationOrGracefulShutdownHandler {
            try await transport.withDeliveries { deliveries in
                try await consume(deliveries)
            }
        } onCancelOrGracefulShutdown: {
            transport.stop()
        }
    }

    /// Handles deliveries until the sequence ends or the bus is cancelled.
    ///
    /// At most `maxConcurrentHandlers` deliveries are in progress at once,
    /// counting those waiting for an earlier delivery with the same
    /// ``OrderingKey``. A delivery is only taken from the transport when it fits.
    private func consume(_ deliveries: Transport.Deliveries) async throws {
        let queues = OrderingQueues<EventDelivery<Transport.Receipt>>()

        try await withThrowingTaskGroup(of: Void.self) { group in
            var running = 0
            var iterator = deliveries.makeAsyncIterator()
            while !Task.isCancelled {
                if running + queues.count >= options.maxConcurrentHandlers {
                    try await group.next()
                    running -= 1
                    continue
                }
                guard let delivery = try await iterator.next(isolation: #isolation) else { break }
                let key = OrderingKey(delivery)
                if let key, !queues.claim(key, for: delivery) { continue }

                running += 1
                group.addTask(name: "process \(delivery.envelope.name) -> \(delivery.group)") {
                    // Handle the delivery, then each one queued behind it.
                    var delivery = delivery
                    while true {
                        await process(delivery)
                        guard let key, !Task.isCancelled, let next = queues.next(for: key) else { return }
                        delivery = next
                    }
                }
            }
            // Leaving the group waits for the deliveries in progress, and those queued behind them.
        }
    }

    /// Handles one delivery, then acknowledges it unless shutdown interrupted it.
    private func process(_ delivery: EventDelivery<Transport.Receipt>) async {
        let envelope = delivery.envelope
        let metadata: Logger.Metadata = [
            "event.id": .string(envelope.id.value),
            "event.correlation_id": .string(envelope.correlationId.value),
            "event.name": .string(envelope.name),
            "event.group": .string(delivery.group),
        ]

        await withLogger(mergingMetadata: metadata) { logger in
            let isFinished = await HandlingScope.$envelope.withValue(envelope) {
                await handle(delivery, logger: logger)
            }
            guard isFinished else { return }
            do {
                try await transport.acknowledge(delivery)
            } catch {
                logger.error("Failed to acknowledge delivery", error: error)
            }
        }
    }

    /// Runs the subscribed handler through the middleware, and logs how it failed.
    ///
    /// - Returns: Whether handling finished, so the delivery can be acknowledged.
    ///   Handling interrupted by shutdown didn't, and a durable transport should
    ///   deliver the event again.
    private func handle(_ delivery: EventDelivery<Transport.Receipt>, logger: Logger) async -> Bool {
        let subscription = EventSubscription(eventName: delivery.envelope.name, group: delivery.group)
        guard let handler = registry.handler(for: subscription) else {
            logger.warning("No handler registered for delivery")
            return true
        }
        guard !Task.isCancelled else { return false }

        do {
            let context = EventContext(envelope: delivery.envelope, group: delivery.group)
            try await middleware.handle(delivery.envelope, context: context) { envelope in
                try await handler(envelope, EventContext(envelope: envelope, group: delivery.group))
            }
        } catch  where error.isShutdownInterruption {
            logger.warning("Event handler interrupted by shutdown", error: error)
            return false
        } catch let error as DecodingError {
            logger.error("Failed to decode event payload", error: error)
        } catch {
            logger.error("Event handler failed", error: error)
        }
        return true
    }
}

extension EventBus: CustomStringConvertible {
    public var description: String { "EventBus<\(Transport.self)>" }
}
