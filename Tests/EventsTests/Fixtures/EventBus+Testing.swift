// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

import Events
import InMemoryLogging
import Logging
import ServiceLifecycleTestKit

func makeBus(maxConcurrentHandlers: Int = 16, capacity: Int = 10_000) -> EventBus<MemoryTransport> {
    EventBus(.memory(capacity: capacity), options: .init(maxConcurrentHandlers: maxConcurrentHandlers))
}

/// Runs the bus while `body` executes, then cancels it and waits for it to stop.
func whileRunning<Transport: EventTransport>(
    _ bus: EventBus<Transport>,
    _ body: () async throws -> Void
) async throws {
    try await withThrowingTaskGroup { group in
        group.addTask { try await bus.run() }
        try await body()
        group.cancelAll()
        try await group.waitForAll()
    }
}

/// Runs the bus while `body` executes, then shuts it down gracefully.
///
/// Returns once the bus finishes handling. `body` can trigger the shutdown earlier itself.
func runUntilShutdown<Transport: EventTransport>(
    _ bus: EventBus<Transport>,
    _ body: @Sendable (GracefulShutdownTestTrigger) async throws -> Void
) async throws {
    try await testGracefulShutdown { trigger in
        try await withThrowingTaskGroup { group in
            group.addTask { try await bus.run() }
            try await body(trigger)
            trigger.triggerGracefulShutdown()
            try await group.waitForAll()
        }
    }
}

/// Runs the bus and shuts it down gracefully, returning once it has handled
/// every event already published.
func runUntilDrained<Transport: EventTransport>(_ bus: EventBus<Transport>) async throws {
    try await testGracefulShutdown { trigger in
        try await withThrowingTaskGroup { group in
            group.addTask { try await bus.run() }
            trigger.triggerGracefulShutdown()
            try await group.waitForAll()
        }
    }
}

extension InMemoryLogHandler {
    func contains(_ level: Logger.Level, _ message: String) -> Bool {
        entries.contains { $0.level == level && $0.message.description == message }
    }
}
