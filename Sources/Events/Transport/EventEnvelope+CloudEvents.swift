// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
public import FoundationEssentials
#else
public import Foundation
#endif

/// CloudEvents 1.0 binary content mode: the payload is the message body, and
/// every attribute is a message header.
///
/// | Envelope | Header |
/// |---|---|
/// | (spec version) | `<prefix>specversion` = `1.0` |
/// | ``EventEnvelope/id`` | `<prefix>id` |
/// | ``EventEnvelope/name`` | `<prefix>type` |
/// | ``EventEnvelope/source`` | `<prefix>source` |
/// | ``EventEnvelope/publishedAt`` | `<prefix>time` (RFC 3339) |
/// | ``EventEnvelope/correlationId`` | `<prefix>correlationid` |
/// | ``EventEnvelope/causationId`` | `<prefix>causationid`, if set |
/// | ``EventEnvelope/partitionKey`` | `<prefix>partitionkey`, if set |
/// | ``EventEnvelope/contentType`` | `content-type` |
/// | ``EventEnvelope/headers`` | as-is |
///
/// The prefix depends on the protocol binding: `ce_` for Kafka and AMQP,
/// `ce-` for HTTP. A Kafka transport should also use the partition key, when
/// present, as the record key.
extension EventEnvelope {
    /// The CloudEvents spec version written and accepted.
    public static let cloudEventsSpecVersion = "1.0"

    private static let contentTypeHeader = "content-type"
    private static let timeFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// The envelope's headers in CloudEvents binary content mode.
    ///
    /// Send ``payload`` as the message body.
    ///
    /// Attribute headers replace any of ``headers`` with the same name.
    public func cloudEventsHeaders(prefix: String = "ce_") -> [String: String] {
        var result = headers
        result[prefix + "specversion"] = Self.cloudEventsSpecVersion
        result[prefix + "id"] = id.value
        result[prefix + "type"] = name
        result[prefix + "source"] = source
        result[prefix + "time"] = Self.timeFormat.format(publishedAt)
        result[prefix + "correlationid"] = correlationId.value
        result[prefix + "causationid"] = causationId?.value
        result[prefix + "partitionkey"] = partitionKey
        result[Self.contentTypeHeader] = contentType
        return result
    }

    /// Reads an envelope from a message in CloudEvents binary content mode,
    /// including ones from other CloudEvents producers.
    ///
    /// Missing optional attributes get defaults: ``correlationId`` becomes the
    /// event's own ID, ``publishedAt`` the time of reading, and
    /// ``contentType`` JSON. Headers that aren't attributes this envelope
    /// models, including other CloudEvents extensions, stay in ``headers``.
    ///
    /// - Throws: ``EventBusError/Code/invalidEnvelope`` when `specversion`,
    ///   `id`, `type` or `source` is missing, the spec version isn't 1.x, or
    ///   `time` isn't RFC 3339.
    public init(
        cloudEventsHeaders: [String: String],
        prefix: String = "ce_",
        payload: Data
    ) throws(EventBusError) {
        var headers = cloudEventsHeaders
        func take(_ attribute: String) -> String? {
            headers.removeValue(forKey: prefix + attribute).flatMap { $0.isEmpty ? nil : $0 }
        }

        let name = take("type")
        func invalid() -> EventBusError {
            EventBusError(code: .invalidEnvelope, eventName: name)
        }

        guard let specVersion = take("specversion"), specVersion.hasPrefix("1.") else { throw invalid() }
        guard let id = take("id"), let name, let source = take("source") else { throw invalid() }

        var publishedAt = Date.now
        if let time = take("time") {
            guard let parsed = Self.parseTime(time) else { throw invalid() }
            publishedAt = parsed
        }

        // HTTP header names are case-insensitive.
        let contentTypeKey = headers.keys.first { $0.lowercased() == Self.contentTypeHeader }
        let contentType = contentTypeKey.flatMap { headers.removeValue(forKey: $0) }

        self.init(
            id: EventID(id),
            name: name,
            source: source,
            publishedAt: publishedAt,
            correlationId: take("correlationid").map(EventID.init),
            causationId: take("causationid").map(EventID.init),
            partitionKey: take("partitionkey"),
            contentType: contentType ?? Self.jsonContentType,
            headers: headers,
            payload: payload
        )
    }

    private static func parseTime(_ time: String) -> Date? {
        if let date = try? timeFormat.parse(time) { return date }
        return try? Date.ISO8601FormatStyle().parse(time)
    }
}
