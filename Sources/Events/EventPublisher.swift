// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// A type that publishes one topic's events.
///
/// A use case holds `any EventPublisher` and does not know what is behind it. The composition
/// root chooses: an ``InProcessEventPublisher`` hands each event to the handlers in the same
/// process, and a broker's driver, such as swift-events-kafka or swift-events-valkey, sends it
/// to the broker.
///
/// ```swift
/// struct BorrowBookUseCase {
///     let loanEvents: any EventPublisher
///
///     func callAsFunction(input: BorrowBookUseCaseInput) async throws {
///         // ...
///         try await loanEvents.publish([event])
///     }
/// }
/// ```
///
/// A driver conforms to this protocol. A publisher is bound to one topic when it is built.
public protocol EventPublisher: Sendable {
    /// Publishes a batch, returning once every event is taken.
    ///
    /// Taken means the events will reach every handler without the caller's help: a broker has
    /// acknowledged them, or every handler in the same process has handled them. Until
    /// this method returns, the caller keeps the batch, typically as rows in an outbox.
    ///
    /// Events with the same key are published in the order they appear in `events`. Events with
    /// different keys may be published in any order, and at the same time.
    ///
    /// An empty batch returns at once, whatever state the publisher is in.
    ///
    /// - Parameter events: The events to publish.
    /// - Throws: Whatever kept an event from being taken: a broker client's own error, or in
    ///   process the error a handler threw. This library wraps none of them. After any error some
    ///   of the batch may have been taken, and the caller publishes the whole batch again.
    func publish(_ events: [Event]) async throws
}
