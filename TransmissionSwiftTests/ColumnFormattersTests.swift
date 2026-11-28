// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import TransmissionSwift

/// The column formatters that feed the native cells.
@Suite("ColumnFormatters")
struct ColumnFormattersTests {
    @Test func speedParts_splitsValueAndUnit() {
        #expect(ColumnFormatters.speedParts(1024) == ("1.0", "KB/s"))
        #expect(ColumnFormatters.speedParts(2_300_000) == ("2.2", "MB/s"))
        #expect(ColumnFormatters.speedParts(500) == ("500.0", "B/s"))
    }

    @Test func speedParts_zeroIsEmDash() {
        // Zero renders as a dash with no unit; the split must not invent one.
        #expect(ColumnFormatters.speedParts(0) == ("\u{2014}", ""))
    }

    @Test func ratio_zeroAndNegativeAreEmDash() {
        // TR_RATIO_NA (-1) / TR_RATIO_INF (-2) clamp to 0 in the model; the
        // formatter must render both, plus a genuine 0, as an em dash.
        #expect(ColumnFormatters.ratio(0) == "\u{2014}")
        #expect(ColumnFormatters.ratio(-1) == "\u{2014}")
        #expect(ColumnFormatters.ratio(-2) == "\u{2014}")
    }

    @Test func lastActivity_nilIsEmDash() {
        #expect(ColumnFormatters.lastActivity(nil) == "\u{2014}")
    }

    @Test func lastActivity_underAMinuteIsJustNow() {
        // Each incremental poll moves activityDate by a second; the text must not.
        let now = Date()
        #expect(ColumnFormatters.lastActivity(now, now: now) == "Just now")
        #expect(ColumnFormatters.lastActivity(now.addingTimeInterval(-1), now: now) == "Just now")
        #expect(ColumnFormatters.lastActivity(now.addingTimeInterval(-59), now: now) == "Just now")
    }

    @Test func lastActivity_daemonClockAheadIsJustNow() {
        // activityDate comes from the daemon's clock; a skew must not read "in 2 sec.".
        let now = Date()
        #expect(ColumnFormatters.lastActivity(now.addingTimeInterval(2), now: now) == "Just now")
    }

    @Test func lastActivity_olderUsesRelativeStyle() {
        let now = Date()
        #expect(ColumnFormatters.lastActivity(now.addingTimeInterval(-60), now: now) == "1 minute ago")
        #expect(ColumnFormatters.lastActivity(now.addingTimeInterval(-3600), now: now) == "1 hour ago")
    }

    @Test func ratio_positiveIsTwoDecimals() {
        #expect(ColumnFormatters.ratio(1.755) == "1.75")
        #expect(ColumnFormatters.ratio(0.4) == "0.40")
    }

    /// The table repaints every visible cell each poll, so minutes-old dates are
    /// memoised per minute.
    @Test @MainActor func relativeDate_formatsOldAndFreshDates() {
        let old = Date.now.addingTimeInterval(-90 * 60)
        let first = ColumnFormatters.relativeDate(old)
        #expect(!first.isEmpty)
        #expect(ColumnFormatters.relativeDate(old) == first)
    }

    /// Second-level text would change on every poll, so the cell stays put.
    @Test @MainActor func relativeDate_underAMinuteIsJustNow() {
        let now = Date.now
        #expect(ColumnFormatters.relativeDate(now) == "Just now")
        #expect(ColumnFormatters.relativeDate(now.addingTimeInterval(-5)) == "Just now")
        #expect(ColumnFormatters.relativeDate(now.addingTimeInterval(2)) == "Just now")
    }
}
