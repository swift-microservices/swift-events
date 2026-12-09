// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

extension Error {
    /// Whether this error means shutdown interrupted a handler, rather than the
    /// handler failing: anything thrown once the bus is cancelled, and
    /// ``EventBusError/Code/stopped`` from publishing while it drains.
    var isShutdownInterruption: Bool {
        Task.isCancelled || (self as? EventBusError)?.code == .stopped
    }
}
