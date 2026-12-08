// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

public struct EventBusOptions: Sendable {
    /// Maximum number of handlers running at the same time.
    ///
    /// With `1`, handlers run one at a time in the order events arrive.
    /// Always at least `1`.
    public let maxConcurrentHandlers: Int

    /// Identifies this service as the publisher of its events.
    ///
    /// Written to each envelope's ``EventEnvelope/source``. CloudEvents recommends a URI, such
    /// as `"/orders-service"` or `"urn:acme:orders"`. Defaults to the process
    /// name.
    public let source: String

    public init(maxConcurrentHandlers: Int = 16, source: String? = nil) {
        precondition(maxConcurrentHandlers > 0, "maxConcurrentHandlers must be at least 1")
        let source = source ?? ProcessInfo.processInfo.processName
        precondition(!source.isEmpty, "source must not be empty")
        self.maxConcurrentHandlers = maxConcurrentHandlers
        self.source = source
    }
}
