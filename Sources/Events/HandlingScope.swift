// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

/// The event whose handler is running in the current task, so events it
/// publishes can inherit its correlation ID and name it as their cause.
enum HandlingScope {
    @TaskLocal static var envelope: EventEnvelope?
}
