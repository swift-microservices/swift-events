// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

/// Unique identifier of a published event.
///
/// Every group that receives the event sees the same `EventID`. The bus
/// creates UUIDs, but any non-empty string is accepted, so events from other
/// CloudEvents producers keep their IDs.
public struct EventID: Sendable, Hashable {
    public let value: String

    /// An ID from another system, such as a CloudEvents `id`.
    public init(_ value: String) {
        precondition(!value.isEmpty, "EventID must not be empty")
        self.value = value
    }

    /// A new, unique ID.
    public init() {
        self.value = UUID().uuidString
    }
}
