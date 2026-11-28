// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import TransmissionCore

@testable import TransmissionSwift

/// The column formatters that feed the native cells.
@Suite("ColumnFormatters")
struct ColumnFormattersTests {
    private let gb = Locale(identifier: "en_GB")
    private let cz = Locale(identifier: "cs_CZ")

    @Test func humanizedSize_usesBinaryUnits() {
        #expect(ColumnFormatters.humanizedSize(0, locale: gb) == "0 bytes")
        #expect(ColumnFormatters.humanizedSize(500, locale: gb) == "500 bytes")
        #expect(ColumnFormatters.humanizedSize(1024, locale: gb) == "1 kB")
        #expect(ColumnFormatters.humanizedSize(2_300_000, locale: gb) == "2.2 MB")
        #expect(ColumnFormatters.humanizedSize(2_400_000_000, locale: gb) == "2.24 GB")
    }

    @Test func humanizedSize_czechUsesDecimalComma() {
        #expect(ColumnFormatters.humanizedSize(2_300_000, locale: cz) == "2,2 MB")
    }

    @Test func humanizedSpeed_appendsPerSecond() {
        #expect(ColumnFormatters.humanizedSpeed(2_300_000, locale: gb) == "2.2 MB/s")
        #expect(ColumnFormatters.humanizedSpeed(0, locale: gb) == "\u{2014}")
    }

    @Test func speedParts_splitsValueAndUnit() {
        #expect(ColumnFormatters.speedParts(1024, locale: gb) == ("1", "kB/s"))
        #expect(ColumnFormatters.speedParts(2_300_000, locale: gb) == ("2.2", "MB/s"))
        #expect(ColumnFormatters.speedParts(500, locale: gb) == ("500", "bytes/s"))
    }

    @Test func speedParts_czechKeepsDecimalCommaInValue() {
        #expect(ColumnFormatters.speedParts(2_300_000, locale: cz) == ("2,2", "MB/s"))
    }

    @Test func speedParts_zeroIsEmDash() {
        // Zero renders as a dash with no unit; the split must not invent one.
        #expect(ColumnFormatters.speedParts(0) == ("\u{2014}", ""))
    }

    @Test(arguments: [
        (Int64(0), "0s"),
        (45, "45s"),
        (750, "12m 30s"),
        (3600, "1h 0m"),
        (259_200, "3d 0h"),
        (300_000, "3d 11h"),
    ])
    func humanizedDuration_twoUnitsTruncated(seconds: Int64, expected: String) {
        #expect(ColumnFormatters.humanizedDuration(seconds, locale: gb) == expected)
    }

    @Test func humanizedETA_capsAtHours() {
        #expect(ColumnFormatters.humanizedETA(180_030.7, status: .downloading, locale: gb) == "50h 0m")
        #expect(ColumnFormatters.humanizedETA(750, status: .downloading, locale: gb) == "12m 30s")
        #expect(ColumnFormatters.humanizedETA(0, status: .downloading, locale: gb) == "0s")
        #expect(ColumnFormatters.humanizedETA(-5, status: .downloading, locale: gb) == "0s")
    }

    @Test func humanizedETA_unknownDependsOnStatus() {
        #expect(ColumnFormatters.humanizedETA(nil, status: .seeding) == "\u{221E}")
        #expect(ColumnFormatters.humanizedETA(nil, status: .paused) == "\u{2014}")
    }

    @Test func ratio_zeroAndNegativeAreEmDash() {
        // TR_RATIO_NA (-1) / TR_RATIO_INF (-2) clamp to 0 in the model; the
        // formatter must render both, plus a genuine 0, as an em dash.
        #expect(ColumnFormatters.ratio(0) == "\u{2014}")
        #expect(ColumnFormatters.ratio(-1) == "\u{2014}")
        #expect(ColumnFormatters.ratio(-2) == "\u{2014}")
    }

    @Test func ratio_positiveIsTwoDecimals() {
        #expect(ColumnFormatters.ratio(1.754, locale: gb) == "1.75")
        #expect(ColumnFormatters.ratio(0.4, locale: gb) == "0.40")
    }

    @Test func ratio_czechUsesDecimalComma() {
        #expect(ColumnFormatters.ratio(1.5, locale: cz) == "1,50")
    }

    @Test func piecesText_groupsDigits() {
        #expect(ColumnFormatters.piecesText(have: 1234, total: 5678, locale: gb) == "1,234/5,678")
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
        #expect(ColumnFormatters.lastActivity(now.addingTimeInterval(-60), now: now, locale: gb) == "1 minute ago")
        #expect(ColumnFormatters.lastActivity(now.addingTimeInterval(-3600), now: now, locale: gb) == "1 hour ago")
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
