// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Foundation
import Testing

struct EventContextTests {
    @Test func defaultsDescribeTheFirstEventOfAFlow() {
        let context = EventContext(eventName: OrderPlaced.eventName, group: "billing")

        #expect(context.correlationId == context.eventId)
        #expect(context.causationId == nil)
        #expect(context.partitionKey == nil)
        #expect(context.source == ProcessInfo.processInfo.processName)
    }
}
