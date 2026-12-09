// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
public import FoundationEssentials
#else
public import Foundation
#endif

// CloudEvents 1.0 binary content mode: the payload is the message body, and
// every attribute is a message header.
extension EventEnvelope {
    /// The CloudEvents specification version that envelopes are written in.
    public static let cloudEventsSpecVersion = "1.0"

    private static let contentTypeHeader = "content-type"

    /// The envelope's message headers in CloudEvents binary content mode.
    ///
    /// Send ``payload`` as the message body. Each attribute becomes a header
    /// named after it, behind `prefix`, which the protocol binding defines:
    ///
    /// | Binding | Prefix |
    /// | --- | --- |
    /// | Kafka | `ce_` |
    /// | AMQP | `cloudEvents_` |
    /// | HTTP | `ce-` |
    ///
    /// Valkey and Redis streams have no binding; use `ce_`. HTTP also requires
    /// header values outside printable ASCII to be percent-encoded, which an
    /// HTTP transport must do itself. A Kafka transport should send
    /// ``partitionKey``, when present, as the record key.
    ///
    /// | Envelope | Header |
    /// | --- | --- |
    /// | | `specversion`: `1.0` |
    /// | ``id`` | `id` |
    /// | ``name`` | `type` |
    /// | ``source`` | `source` |
    /// | ``publishedAt`` | `time`, in RFC 3339 |
    /// | ``correlationId`` | `correlationid` |
    /// | ``causationId`` | `causationid`, when set |
    /// | ``partitionKey`` | `partitionkey`, when set |
    /// | ``contentType`` | `content-type`, without the prefix |
    /// | ``headers`` | each header as it is |
    ///
    /// Attribute headers replace any of ``headers`` with the same name.
    ///
    /// - Parameter prefix: The binding's attribute prefix.
    public func cloudEventsHeaders(prefix: String = "ce_") -> [String: String] {
        var result = headers
        result[prefix + "specversion"] = Self.cloudEventsSpecVersion
        result[prefix + "id"] = id.value
        result[prefix + "type"] = name
        result[prefix + "source"] = source
        result[prefix + "time"] = RFC3339.string(from: publishedAt)
        result[prefix + "correlationid"] = correlationId.value
        result[prefix + "causationid"] = causationId?.value
        result[prefix + "partitionkey"] = partitionKey
        result[Self.contentTypeHeader] = contentType
        return result
    }

    /// Reads an envelope from a message in CloudEvents binary content mode,
    /// including one from another CloudEvents producer.
    ///
    /// Header names are matched case-insensitively. Missing optional attributes
    /// get defaults: ``correlationId`` becomes the event's own ID,
    /// ``publishedAt`` the time of reading, and ``contentType`` JSON. Headers
    /// this envelope doesn't model, including other CloudEvents attributes such
    /// as `subject` and extensions, stay in ``headers`` under their original
    /// names.
    ///
    /// - Parameters:
    ///   - cloudEventsHeaders: The message's headers.
    ///   - prefix: The binding's attribute prefix, as in ``cloudEventsHeaders(prefix:)``.
    ///   - payload: The message body.
    /// - Throws: ``EventBusError/Code/invalidEnvelope`` when `specversion`, `id`,
    ///   `type` or `source` is missing or empty, the specification version isn't
    ///   1.x, or `time` isn't RFC 3339.
    public init(
        cloudEventsHeaders: [String: String],
        prefix: String = "ce_",
        payload: Data
    ) throws(EventBusError) {
        var headers = cloudEventsHeaders
        func take(_ header: String) -> String? {
            guard let key = headers.keys.first(where: { $0.lowercased() == header.lowercased() }) else { return nil }
            return headers.removeValue(forKey: key).flatMap { $0.isEmpty ? nil : $0 }
        }

        let name = take(prefix + "type")
        let invalid = EventBusError(code: .invalidEnvelope, eventName: name)
        guard let specVersion = take(prefix + "specversion"), specVersion.hasPrefix("1.") else { throw invalid }
        guard let id = take(prefix + "id"), let name, let source = take(prefix + "source") else { throw invalid }

        var publishedAt = Date.now
        if let time = take(prefix + "time") {
            guard let date = RFC3339.date(from: time) else { throw invalid }
            publishedAt = date
        }

        self.init(
            id: EventID(id),
            name: name,
            source: source,
            publishedAt: publishedAt,
            correlationId: take(prefix + "correlationid").map(EventID.init),
            causationId: take(prefix + "causationid").map(EventID.init),
            partitionKey: take(prefix + "partitionkey"),
            contentType: take(Self.contentTypeHeader) ?? Self.jsonContentType,
            headers: headers,
            payload: payload
        )
    }
}
