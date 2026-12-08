// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// Collects values from handlers so a test can wait for them.
final class Recorder<Value: Sendable>: Sendable {
    private let stream: AsyncStream<Value>
    private let continuation: AsyncStream<Value>.Continuation

    init() {
        (stream, continuation) = AsyncStream.makeStream(of: Value.self)
    }

    func record(_ value: Value) {
        continuation.yield(value)
    }

    /// Waits for the next `count` values.
    func next(_ count: Int) async -> [Value] {
        var values: [Value] = []
        for await value in stream {
            values.append(value)
            if values.count == count { break }
        }
        return values
    }

    /// Everything recorded so far.
    ///
    /// Call once nothing records any more, such
    /// as after the bus has drained.
    func all() async -> [Value] {
        continuation.finish()
        var values: [Value] = []
        for await value in stream {
            values.append(value)
        }
        return values
    }
}
