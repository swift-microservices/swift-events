// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
public import FoundationEssentials
#else
public import Foundation
#endif

/// An event as transports see it: identity, metadata and encoded payload.
///
/// The fields follow the CloudEvents 1.0 attributes, so an envelope can be
/// written to and read from any broker in CloudEvents binary mode with
/// ``cloudEventsHeaders(prefix:)`` and ``init(cloudEventsHeaders:prefix:payload:)``.
///
/// Transports never see Swift event types, only this, so every transport
/// moves the same bytes.
public struct EventEnvelope: Sendable {
    /// CloudEvents `id`.
    public let id: EventID
    /// The event's ``Event/eventName``.
    ///
    /// CloudEvents `type`.
    public let name: String
    /// The service that published the event.
    ///
    /// CloudEvents `source`.
    public let source: String
    /// CloudEvents `time`.
    public let publishedAt: Date
    /// Groups every event in one logical flow.
    ///
    /// A new flow's first event uses its own ID; events published while handling
    /// another event inherit that event's correlation ID. CloudEvents
    /// `correlationid` extension.
    public let correlationId: EventID
    /// The ID of the event whose handler published this one.
    ///
    /// `nil` for the first event in a flow. CloudEvents `causationid` extension.
    public let causationId: EventID?
    /// Groups events that must stay in order; see ``Event/partitionKey``.
    ///
    /// CloudEvents `partitionkey` extension.
    public let partitionKey: String?
    /// The payload's media type.
    ///
    /// CloudEvents `datacontenttype`.
    public let contentType: String
    /// Free-form metadata such as trace context.
    public var headers: [String: String]
    /// The encoded ``Event``.
    ///
    /// CloudEvents `data`.
    public let payload: Data

    /// The content type of payloads the bus encodes.
    public static let jsonContentType = "application/json"

    /// Creates an envelope.
    ///
    /// The bus creates them on publish; a transport creates them when it reads
    /// events from a broker.
    ///
    /// - Parameters:
    ///   - id: The event's unique ID.
    ///   - name: The event's ``Event/eventName``.
    ///   - source: The service that published the event.
    ///   - publishedAt: When the event was published.
    ///   - correlationId: The flow the event belongs to. Defaults to `id`, starting a new flow.
    ///   - causationId: The event whose handler published this one, if any.
    ///   - partitionKey: Groups events that must stay in order, if any.
    ///   - contentType: The payload's media type.
    ///   - headers: Free-form metadata such as trace context.
    ///   - payload: The encoded event.
    public init(
        id: EventID = EventID(),
        name: String,
        source: String,
        publishedAt: Date = .now,
        correlationId: EventID? = nil,
        causationId: EventID? = nil,
        partitionKey: String? = nil,
        contentType: String = EventEnvelope.jsonContentType,
        headers: [String: String] = [:],
        payload: Data
    ) {
        self.id = id
        self.name = name
        self.source = source
        self.publishedAt = publishedAt
        self.correlationId = correlationId ?? id
        self.causationId = causationId
        self.partitionKey = partitionKey
        self.contentType = contentType
        self.headers = headers
        self.payload = payload
    }
}
