// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import Synchronization
import Testing

/// What publishing and handling promise in one process.
struct InProcessEventPublisherTests {
    private static let borrowed = Event(key: Array("loan-1".utf8), value: [1])
    private static let returned = Event(key: Array("loan-1".utf8), value: [2])

    let publisher = InProcessEventPublisher()

    @Test("A batch reaches every handler, in order, before publish returns")
    func batchReachesEveryHandlerInOrder() async throws {
        let first = RecordingHandler()
        let second = RecordingHandler()
        publisher.subscribe(first)
        publisher.subscribe(second)

        try await publisher.publish([Self.borrowed, Self.returned])

        #expect(first.events == [Self.borrowed, Self.returned])
        #expect(second.events == [Self.borrowed, Self.returned])
    }

    @Test("A handler that throws fails the batch with its own error, and no later handler sees the event")
    func throwingHandlerFailsTheBatch() async {
        let later = RecordingHandler()
        publisher.subscribe(FailingHandler())
        publisher.subscribe(later)

        await #expect(throws: HandlingError.self) {
            try await publisher.publish([Self.borrowed])
        }
        #expect(later.events.isEmpty)
    }

    @Test("A batch published again reaches a handler that already handled it")
    func republishedBatchIsHandledAgain() async throws {
        let recorder = RecordingHandler()
        publisher.subscribe(recorder)

        try await publisher.publish([Self.borrowed])
        try await publisher.publish([Self.borrowed])

        #expect(recorder.events == [Self.borrowed, Self.borrowed])
    }

    @Test("A batch published with no handler is dropped, and a handler sees only what is published after it subscribes")
    func handlerMissesWhatWasPublishedBeforeItSubscribed() async throws {
        let late = RecordingHandler()

        try await publisher.publish([Self.borrowed])
        publisher.subscribe(late)
        try await publisher.publish([Self.returned])

        #expect(late.events == [Self.returned])
    }
}

/// Records every event it is handed, in order.
private final class RecordingHandler: EventHandler {
    private let recorded = Mutex<[Event]>([])

    var events: [Event] {
        recorded.withLock { $0 }
    }

    func handle(_ event: Event) async throws {
        recorded.withLock { $0.append(event) }
    }
}

private struct HandlingError: Error {}

/// Fails every event.
private struct FailingHandler: EventHandler {
    func handle(_ event: Event) async throws {
        throw HandlingError()
    }
}
