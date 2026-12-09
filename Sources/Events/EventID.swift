// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

/// The unique identifier of a published event.
///
/// Every group that receives an event, and every redelivery of it, sees the
/// same ID, so handlers can use it to recognize an event they already handled.
/// The bus creates UUIDs, but any non-empty string is accepted, so events from
/// other CloudEvents producers keep their IDs.
public struct EventID: Sendable, Hashable {
    /// The ID as text.
    public let value: String

    /// Creates an ID from another system's identifier, such as a CloudEvents `id`.
    ///
    /// - Parameter value: The identifier. It should not be empty.
    public init(_ value: String) {
        self.value = value
    }

    /// Creates a new, unique ID.
    public init() {
        self.value = UUID().uuidString
    }
}
