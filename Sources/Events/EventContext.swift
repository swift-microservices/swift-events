// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
public import FoundationEssentials
#else
public import Foundation
#endif

/// The facts about a delivery that a handler receives alongside its event.
///
/// Events the handler publishes inherit ``correlationId`` and get ``eventId``
/// as their causation ID, automatically. For logging, read `Logger.current` in
/// the handler: it carries `event.id`, `event.correlation_id`, `event.name` and
/// `event.group`.
public struct EventContext: Sendable {
    /// The event's unique ID, the same for every group and every redelivery.
    public let eventId: EventID

    /// The event's ``Event/eventName``.
    public let eventName: String

    /// The service that published the event.
    public let source: String

    /// The subscription group handling this delivery.
    public let group: String

    /// When the event was published.
    public let publishedAt: Date

    /// The flow the event belongs to.
    public let correlationId: EventID

    /// The event whose handler published this one, if any.
    public let causationId: EventID?

    /// The event's ``Event/partitionKey``, if any.
    public let partitionKey: String?

    /// Free-form metadata such as trace context.
    public let headers: [String: String]

    /// Creates a context, such as for testing a handler by calling it directly.
    ///
    /// The bus creates contexts for handlers. Everything but the event name and
    /// group has a default.
    ///
    /// - Parameters:
    ///   - eventId: The event's unique ID.
    ///   - eventName: The event's ``Event/eventName``.
    ///   - source: The service that published the event. Defaults to the process name.
    ///   - group: The subscription group handling the delivery.
    ///   - publishedAt: When the event was published.
    ///   - correlationId: The flow the event belongs to. Defaults to `eventId`, as for the first event in a flow.
    ///   - causationId: The event whose handler published this one, if any.
    ///   - partitionKey: The event's partition key, if any.
    ///   - headers: Free-form metadata such as trace context.
    public init(
        eventId: EventID = EventID(),
        eventName: String,
        source: String? = nil,
        group: String,
        publishedAt: Date = .now,
        correlationId: EventID? = nil,
        causationId: EventID? = nil,
        partitionKey: String? = nil,
        headers: [String: String] = [:]
    ) {
        self.eventId = eventId
        self.eventName = eventName
        self.source = source ?? ProcessInfo.processInfo.processName
        self.group = group
        self.publishedAt = publishedAt
        self.correlationId = correlationId ?? eventId
        self.causationId = causationId
        self.partitionKey = partitionKey
        self.headers = headers
    }

    /// Creates the context for a group receiving an envelope.
    init(envelope: EventEnvelope, group: String) {
        self.init(
            eventId: envelope.id,
            eventName: envelope.name,
            source: envelope.source,
            group: group,
            publishedAt: envelope.publishedAt,
            correlationId: envelope.correlationId,
            causationId: envelope.causationId,
            partitionKey: envelope.partitionKey,
            headers: envelope.headers
        )
    }
}
