// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Foundation
import Testing

struct EventEnvelopeCloudEventsTests {
    static let publishedAt = Date(timeIntervalSince1970: 1_765_000_000.25)

    let envelope = EventEnvelope(
        id: EventID("event-2"),
        name: OrderPlaced.eventName,
        source: "/orders",
        publishedAt: publishedAt,
        correlationId: EventID("event-1"),
        causationId: EventID("event-1"),
        partitionKey: "order-7",
        headers: ["traceparent": "00-abc-def-01"],
        payload: Data(#"{"orderId":7}"#.utf8)
    )

    @Test func writesEveryAttributeAsABinaryModeHeader() {
        #expect(
            envelope.cloudEventsHeaders() == [
                "ce_specversion": "1.0",
                "ce_id": "event-2",
                "ce_type": "orders.order-placed.v1",
                "ce_source": "/orders",
                "ce_time": "2025-12-06T05:46:40.250Z",
                "ce_correlationid": "event-1",
                "ce_causationid": "event-1",
                "ce_partitionkey": "order-7",
                "content-type": "application/json",
                "traceparent": "00-abc-def-01",
            ]
        )
    }

    @Test(arguments: ["ce_", "ce-"])
    func readsBackWhatItWrites(prefix: String) throws {
        let read = try EventEnvelope(
            cloudEventsHeaders: envelope.cloudEventsHeaders(prefix: prefix),
            prefix: prefix,
            payload: envelope.payload
        )

        #expect(read.id == envelope.id)
        #expect(read.name == envelope.name)
        #expect(read.source == envelope.source)
        #expect(read.publishedAt == envelope.publishedAt)
        #expect(read.correlationId == envelope.correlationId)
        #expect(read.causationId == envelope.causationId)
        #expect(read.partitionKey == envelope.partitionKey)
        #expect(read.contentType == envelope.contentType)
        #expect(read.headers == envelope.headers)
        #expect(read.payload == envelope.payload)
    }

    @Test func readsAMinimalEventFromAnotherProducer() throws {
        let read = try EventEnvelope(
            cloudEventsHeaders: [
                "ce_specversion": "1.0",
                "ce_id": "A234-1234-1234",
                "ce_type": "com.example.someevent",
                "ce_source": "https://example.com/source",
                "ce_comexampleextension": "value",
                "Content-Type": "application/cloudevents+json",
            ],
            payload: Data()
        )

        #expect(read.id == EventID("A234-1234-1234"))
        #expect(read.correlationId == read.id, "A missing correlation ID starts a new flow")
        #expect(read.causationId == nil)
        #expect(read.contentType == "application/cloudevents+json")
        #expect(read.headers == ["ce_comexampleextension": "value"], "Unknown extensions are kept")
    }

    @Test func matchesHeaderNamesCaseInsensitively() throws {
        let read = try EventEnvelope(
            cloudEventsHeaders: [
                "Ce-Specversion": "1.0",
                "Ce-Id": "1",
                "Ce-Type": "t",
                "Ce-Source": "/s",
                "Content-Type": "application/json",
            ],
            prefix: "ce-",
            payload: Data()
        )

        #expect(read.id == EventID("1"))
        #expect(read.headers.isEmpty)
    }

    struct InvalidMessage: Sendable, CustomTestStringConvertible {
        static let valid = ["ce_specversion": "1.0", "ce_id": "1", "ce_type": "t", "ce_source": "/s"]

        let testDescription: String
        let headers: [String: String]

        init(_ description: String, _ change: (inout [String: String]) -> Void) {
            var headers = Self.valid
            change(&headers)
            self.testDescription = description
            self.headers = headers
        }
    }

    @Test(arguments: [
        InvalidMessage("missing specversion") { $0["ce_specversion"] = nil },
        InvalidMessage("unsupported specversion") { $0["ce_specversion"] = "0.3" },
        InvalidMessage("missing id") { $0["ce_id"] = nil },
        InvalidMessage("empty id") { $0["ce_id"] = "" },
        InvalidMessage("missing type") { $0["ce_type"] = nil },
        InvalidMessage("missing source") { $0["ce_source"] = nil },
        InvalidMessage("time not RFC 3339") { $0["ce_time"] = "yesterday" },
    ])
    func rejectsAnInvalidMessage(_ message: InvalidMessage) {
        let error = #expect(throws: EventBusError.self) {
            try EventEnvelope(cloudEventsHeaders: message.headers, payload: Data())
        }
        #expect(error?.code == .invalidEnvelope)
    }

    @Test(
        arguments: [
            ("2018-04-05T17:31:00Z", 1_522_949_460),
            ("2018-04-05T17:31:00.250Z", 1_522_949_460.25),
            ("2018-04-05T20:31:00+03:00", 1_522_949_460),
        ] as [(String, TimeInterval)]
    )
    func readsRFC3339Times(time: String, secondsSince1970: TimeInterval) throws {
        var headers = InvalidMessage.valid
        headers["ce_time"] = time

        let read = try EventEnvelope(cloudEventsHeaders: headers, payload: Data())

        #expect(read.publishedAt == Date(timeIntervalSince1970: secondsSince1970))
    }
}
