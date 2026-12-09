// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

/// Options for an ``EventBus``.
public struct EventBusOptions: Sendable {
    /// The most handlers that run at the same time.
    ///
    /// Each group still handles events with the same ``Event/partitionKey`` one
    /// at a time. With `1`, every event is handled in the order the transport
    /// delivers it. Always at least `1`.
    public let maxConcurrentHandlers: Int

    /// Identifies this service as the publisher of its events.
    ///
    /// Written to each envelope's ``EventEnvelope/source``. CloudEvents
    /// recommends a URI, such as `/orders-service` or `urn:acme:orders`.
    public let source: String

    /// Creates options.
    ///
    /// - Parameters:
    ///   - maxConcurrentHandlers: The most handlers that run at the same time. Must be at least `1`.
    ///   - source: Identifies this service as the publisher of its events. Defaults to the process name.
    public init(maxConcurrentHandlers: Int = 16, source: String? = nil) {
        precondition(maxConcurrentHandlers > 0, "maxConcurrentHandlers must be at least 1")
        let source = source ?? ProcessInfo.processInfo.processName
        precondition(!source.isEmpty, "source must not be empty")
        self.maxConcurrentHandlers = maxConcurrentHandlers
        self.source = source
    }
}
