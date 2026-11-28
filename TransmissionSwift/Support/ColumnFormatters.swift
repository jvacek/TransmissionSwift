// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import TransmissionCore

nonisolated enum ColumnFormatters {
    private static func byteCountStyle(_ locale: Locale) -> ByteCountFormatStyle {
        ByteCountFormatStyle(style: .binary, spellsOutZero: false, locale: locale)
    }

    static func humanizedSize(_ bytes: Int64, locale: Locale = .autoupdatingCurrent) -> String {
        byteCountStyle(locale).format(bytes)
    }

    /// The unit the speed limits are expressed in, such as `kB/s`. A symbol, so
    /// it is data and stays out of the catalogue.
    static var kilobyteRateSymbol: String {
        String(localized: "\(UnitInformationStorage.kilobytes.symbol)/s")
    }

    static func humanizedSpeed(_ bytesPerSecond: Int64, locale: Locale = .autoupdatingCurrent) -> String {
        if bytesPerSecond == 0 { return "\u{2014}" }
        let size = humanizedSize(bytesPerSecond, locale: locale)
        return String(
            localized: "\(size)/s", locale: locale,
            comment: "Transfer speed, such as 2.2 MB/s; the placeholder is a size or unit")
    }

    /// Splits `humanizedSpeed` into its numeric and unit parts ("2.2", "MB/s")
    /// for the native two-part speed cell. The raw string is still used for the
    /// accessibility label.
    static func speedParts(_ bytesPerSecond: Int64, locale: Locale = .autoupdatingCurrent) -> (
        value: String, unit: String
    ) {
        if bytesPerSecond == 0 { return ("\u{2014}", "") }
        // The formatter's attributed runs mark number and unit, so the split
        // holds for any separator or unit-first order.
        let attributed = byteCountStyle(locale).attributed.format(bytesPerSecond)
        var value = ""
        var unit = ""
        for run in attributed.runs {
            let text = String(attributed[run.range].characters)
            switch run.byteCount {
            case .value?, .spelledOutValue?: value += text
            case .unit?: unit += text
            default: break
            }
        }
        return (
            value,
            String(
                localized: "\(unit)/s", locale: locale,
                comment: "Transfer speed, such as 2.2 MB/s; the placeholder is a size or unit")
        )
    }

    /// Two units, truncated, with zero units kept ("3d 0h") to match the
    /// fixed-granularity text the columns had before.
    private static func formatDuration(
        _ duration: Duration, allowedUnits: Set<Duration.UnitsFormatStyle.Unit>, locale: Locale
    ) -> String {
        // Showing zero units would render a zero duration as "0d 0h 0m 0s".
        let units: Set<Duration.UnitsFormatStyle.Unit> = duration < .seconds(1) ? [.seconds] : allowedUnits
        let style = Duration.UnitsFormatStyle(
            allowedUnits: units,
            width: .narrow,
            maximumUnitCount: 2,
            zeroValueUnits: .show(length: 1),
            fractionalPart: .hide(rounded: .towardZero)
        )
        .locale(locale)
        return duration.formatted(style)
    }

    /// Renders a total active-time span ("3d 4h", "12m 30s") for stats displays.
    static func humanizedDuration(_ totalSeconds: Int64, locale: Locale = .autoupdatingCurrent) -> String {
        formatDuration(
            .seconds(max(totalSeconds, 0)), allowedUnits: [.days, .hours, .minutes, .seconds], locale: locale)
    }

    static func humanizedETA(
        _ eta: TimeInterval?, status: TorrentStatus, locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard let eta, eta.isFinite else {
            switch status {
            case .seeding, .completed: return "\u{221E}"
            case .paused, .error, .queued: return "\u{2014}"
            default: return "\u{2014}"
            }
        }
        return formatDuration(.seconds(max(eta, 0)), allowedUnits: [.hours, .minutes, .seconds], locale: locale)
    }

    // A Sendable FormatStyle rather than a shared RelativeDateTimeFormatter: Swift 6
    // rejects non-Sendable statics, and Foundation caches the locale data itself.
    /// Memoised per minute: formatting builds ICU formatters, which made every
    /// repaint of the visible rows expensive. The text is minute-granular, so
    /// entries only go stale when the minute rolls over, which also drops them.
    @MainActor
    static func relativeDate(_ date: Date) -> String {
        let now = Date.now
        // Seconds-level text changed on every poll, and a daemon clock slightly
        // ahead read "in 1 sec.".
        guard now.timeIntervalSince(date) >= 60 else { return justNow }
        let minute = Int(now.timeIntervalSince1970 / 60)
        if minute != relativeDateCacheMinute {
            relativeDateCache.removeAll(keepingCapacity: true)
            relativeDateCacheMinute = minute
        }
        if let cached = relativeDateCache[date] { return cached }
        let text = formatRelative(date)
        relativeDateCache[date] = text
        return text
    }

    private static func formatRelative(_ date: Date) -> String {
        date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))
    }

    @MainActor private static var relativeDateCache: [Date: String] = [:]
    @MainActor private static var relativeDateCacheMinute: Int?

    /// Under a minute (including small daemon clock skew) collapses to "Just now",
    /// so the text stays stable while `activityDate` moves on every poll.
    static func lastActivity(_ date: Date?, now: Date = .now, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date else { return "\u{2014}" }
        if now.timeIntervalSince(date) < 60 { return justNow }
        return date.formatted(Date.RelativeFormatStyle(presentation: .named, locale: locale))
    }

    private static var justNow: String {
        String(localized: "Just now", comment: "Relative time for an event less than a minute ago")
    }

    static func queuePosition(_ position: Int?) -> String {
        position.map { "#\($0)" } ?? "\u{2014}"
    }

    /// Ratios are non-negative; zero (unknown / not started) renders as an em
    /// dash rather than a misleading "0.00". Negative values are treated the
    /// same way defensively.
    static func ratio(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
        guard value > 0 else { return "\u{2014}" }
        return value.formatted(.number.precision(.fractionLength(2)).locale(locale))
    }

    static func piecesText(have: Int, total: Int, locale: Locale = .autoupdatingCurrent) -> String {
        "\(have.formatted(.number.locale(locale)))/\(total.formatted(.number.locale(locale)))"
    }

    static func truncatedPath(_ path: String, relativeTo base: String?) -> String {
        guard let base = base, !base.isEmpty else { return path }
        if path == base { return "./" }
        if path.hasPrefix(base + "/") {
            return String(path.dropFirst(base.count + 1))
        }
        return path
    }
}
