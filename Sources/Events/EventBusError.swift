// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// An error thrown by the event bus or its transport.
public struct EventBusError: Error, CustomStringConvertible {
    /// What went wrong.
    ///
    /// New codes may be added in any release, so a `switch` over codes needs a
    /// `default` case.
    public struct Code: Sendable, Hashable, CustomStringConvertible {
        private enum Base: String, Sendable {
            case stopped
            case bufferFull
            case invalidEnvelope
        }

        private let base: Base

        private init(_ base: Base) {
            self.base = base
        }

        /// The transport has stopped and no longer accepts events.
        public static let stopped = Code(.stopped)

        /// The transport's buffer is full, so the event wasn't published.
        public static let bufferFull = Code(.bufferFull)

        /// A message read from a broker isn't a valid CloudEvent: a required
        /// attribute is missing or malformed.
        public static let invalidEnvelope = Code(.invalidEnvelope)

        public var description: String { base.rawValue }
    }

    /// What went wrong.
    public let code: Code

    /// The name of the event being published or read, when known.
    public let eventName: String?

    /// Creates an error.
    ///
    /// - Parameters:
    ///   - code: What went wrong.
    ///   - eventName: The name of the event being published or read, when known.
    public init(code: Code, eventName: String? = nil) {
        self.code = code
        self.eventName = eventName
    }

    public var description: String {
        if let eventName {
            "EventBusError.\(code) (\(eventName))"
        } else {
            "EventBusError.\(code)"
        }
    }
}
