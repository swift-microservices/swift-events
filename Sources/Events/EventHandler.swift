// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A type that handles one topic's events, one at a time.
///
/// A handler is what the application writes to react to a topic. It decodes an event's payload
/// and acts on it, and knows nothing of what delivers it: the composition root subscribes the
/// handler to an ``InProcessEventPublisher``, or hands it to a broker driver's subscriber.
///
/// ```swift
/// struct LoanEventHandler: EventHandler {
///     let recordBookBorrow: RecordBookBorrowUseCase
///
///     func handle(_ event: Event) async throws {
///         let loanEvent = try LoanEvent(serializedBytes: event.value)
///         try await recordBookBorrow(input: RecordBookBorrowUseCaseInput(loanEvent))
///     }
/// }
/// ```
public protocol EventHandler: Sendable {
    /// Handles one event.
    ///
    /// Returning moves past the event. Throwing hands the same event over again, at once or
    /// later, as the driver decides, so a handler is never moved past an event this method has
    /// not finished.
    ///
    /// An event may arrive more than once, and events with different keys in any order: this
    /// method must be safe to run twice. Key its write by the fact the event records, or by an id
    /// the event carries.
    ///
    /// To move past an event no retry can make acceptable, such as one that does not decode,
    /// return.
    ///
    /// - Parameter event: The event to handle.
    func handle(_ event: Event) async throws
}
