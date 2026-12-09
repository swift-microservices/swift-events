// Copyright (c) 2026 Zaid Rahhawi
// SPDX-License-Identifier: MIT
// See LICENSE for license information.

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

/// RFC 3339 timestamps, as CloudEvents' `time` attribute and event payloads
/// write them.
enum RFC3339 {
    private static let withFractionalSeconds = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let withoutFractionalSeconds = Date.ISO8601FormatStyle()

    /// Formats `date` in UTC with millisecond precision, such as
    /// `2026-12-09T02:06:28.250Z`.
    static func string(from date: Date) -> String {
        withFractionalSeconds.format(date)
    }

    /// Parses a timestamp with or without fractional seconds and with any UTC
    /// offset, or returns `nil` when `string` isn't RFC 3339.
    static func date(from string: String) -> Date? {
        (try? withFractionalSeconds.parse(string)) ?? (try? withoutFractionalSeconds.parse(string))
    }
}
