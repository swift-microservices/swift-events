// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Error thrown by the event bus.
public struct EventBusError: Error {
    public enum Code: Sendable {
        /// The bus has stopped and no longer accepts events.
        case stopped
        /// The transport's buffer is full. The event was not published.
        case bufferFull
        /// A message read from a broker isn't a valid CloudEvent: a required
        /// attribute is missing or malformed.
        case invalidEnvelope
    }

    public let code: Code
    /// The event being published when the error occurred.
    public let eventName: String?

    public init(code: Code, eventName: String? = nil) {
        self.code = code
        self.eventName = eventName
    }
}
