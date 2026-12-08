// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
public import FoundationEssentials
#else
public import Foundation
#endif

/// Context passed to an event handler alongside the event.
///
/// Events the handler publishes inherit ``correlationId``, and get
/// ``eventId`` as their causation ID, automatically.
///
/// For logging, read `Logger.current` in the handler: it carries `event.id`,
/// `event.correlation_id`, `event.name` and `event.group`.
public struct EventContext: Sendable {
    public let eventId: EventID
    public let eventName: String
    /// The service that published the event.
    public let source: String
    /// The subscription group handling this delivery.
    public let group: String
    public let publishedAt: Date
    /// Groups every event in one logical flow.
    public let correlationId: EventID
    /// The event whose handler published this one, if any.
    public let causationId: EventID?
    public let partitionKey: String?
    public var headers: [String: String]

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
    ///   - partitionKey: Groups events that must stay in order, if any.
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
}
