// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import TransmissionCore

/// Display-side extensions on the domain types. Kept in the app target so the
/// core stays presentation-free.
extension TorrentStatus {
    nonisolated var displayLabel: String {
        switch self {
        case .downloading: return String(localized: "Downloading")
        case .seeding: return String(localized: "Seeding")
        case .paused: return String(localized: "Paused")
        case .checking: return String(localized: "Checking")
        case .queued: return String(localized: "Queued")
        case .error: return String(localized: "Error")
        case .completed: return String(localized: "Completed")
        }
    }

    /// Semantic status colour. Matches the Liquid Glass guidance: colour is
    /// reserved for status indicators, the rest of the chrome stays mono.
    var displayColor: Color {
        Color(nsColor: nsDisplayColor)
    }

    /// AppKit colour for the native table cells, mirrors `displayColor`.
    var nsDisplayColor: NSColor {
        switch self {
        case .downloading: return .systemBlue
        case .seeding, .completed: return .systemGreen
        case .paused, .queued: return .secondaryLabelColor
        case .checking: return .systemOrange
        case .error: return .systemRed
        }
    }
}

extension Torrent {
    /// Progress-bar tint. A verify shows in the checking colour even when an
    /// error owns the status, since the bar then shows the verify's progress.
    /// A torrent waiting in the verify queue isn't being hashed yet, so it
    /// gets the idle grey.
    var progressNSColor: NSColor {
        switch activity {
        case .verifying: return TorrentStatus.checking.nsDisplayColor
        case .verifyQueued: return TorrentStatus.queued.nsDisplayColor
        default: return status.nsDisplayColor
        }
    }
}

extension TorrentPriority {
    var displayLabel: String {
        switch self {
        case .low: return String(localized: "Low")
        case .normal: return String(localized: "Normal")
        case .high: return String(localized: "High")
        }
    }

    /// Priority glyph, shared by the table column, the context-menu submenu,
    /// the file-inspector dropdown, and the General-tab picker. High/low are
    /// directional chevrons; normal is a neutral ring (not a dash).
    var systemImage: String {
        switch self {
        case .high: return "chevron.up"
        case .normal: return "circle"
        case .low: return "chevron.down"
        }
    }

    var displayColor: Color {
        switch self {
        case .high: return .orange
        case .normal: return .gray
        case .low: return .blue
        }
    }

    /// AppKit colour for the native table cells, mirrors `displayColor`.
    var nsDisplayColor: NSColor {
        switch self {
        case .high: return .systemOrange
        case .normal: return .systemGray
        case .low: return .systemBlue
        }
    }
}

extension TorrentFile {
    /// For multi-file torrents Transmission reports each file's path relative to
    /// the download directory, so the first component is the torrent's base
    /// directory. Stripping it shows the file as it appears inside the torrent.
    /// Single-file torrents have no separator and are returned unchanged.
    var displayName: String {
        let separators = CharacterSet(charactersIn: "/\\")
        guard let firstSeparator = name.rangeOfCharacter(from: separators) else {
            return name
        }
        return String(name[firstSeparator.upperBound...])
    }
}

extension TorrentError {
    /// The daemon's own wording where it gave one; it isn't translated.
    nonisolated var displayMessage: String {
        switch self {
        case .daemon(let code, let message):
            message.isEmpty ? String(localized: "Error \(code)") : message
        case .allTrackersFailed(let reasons) where reasons.isEmpty:
            String(localized: "All trackers failed")
        case .allTrackersFailed(let reasons):
            String(
                localized: "All trackers failed: \(ListFormatter.localizedString(byJoining: reasons))",
                comment: "The list holds the trackers' own error messages.")
        }
    }
}

extension TrackerAnnounceStatus {
    /// Empty when only the tracker list was fetched, without stats.
    nonisolated var displayMessage: String {
        switch self {
        case .failed(let reason):
            reason.isEmpty ? String(localized: "Announce failed") : reason
        case .working(let lastAnnounce?):
            String(localized: "Announced \(lastAnnounce.formatted(.relative(presentation: .named)))")
        case .working(nil):
            String(localized: "Working")
        case .waiting:
            String(localized: "Waiting to announce")
        case .notYetAnnounced:
            String(localized: "Not yet announced")
        case .unknown:
            ""
        }
    }
}

extension TrackerState {
    var displayLabel: String {
        switch self {
        case .working: return String(localized: "Working")
        case .idle: return String(localized: "Idle")
        case .error: return String(localized: "Error")
        }
    }

    var displayColor: Color {
        switch self {
        case .working: return .green
        case .idle: return .secondary
        case .error: return .red
        }
    }
}

extension InspectorTab {
    var displayLabel: String {
        switch self {
        case .general: return String(localized: "General")
        case .files: return String(localized: "Files")
        case .peers: return String(localized: "Peers")
        case .trackers: return String(localized: "Trackers")
        }
    }
    var systemImage: String {
        switch self {
        case .general: return "info.circle"
        case .files: return "folder"
        case .peers: return "person.2"
        case .trackers: return "antenna.radiowaves.left.and.right"
        }
    }
}

extension TagColor {
    /// Matches Finder's default tag labels.
    var displayName: String {
        switch self {
        case .red: String(localized: "Red")
        case .orange: String(localized: "Orange")
        case .yellow: String(localized: "Yellow")
        case .green: String(localized: "Green")
        case .blue: String(localized: "Blue")
        case .purple: String(localized: "Purple")
        case .gray: String(localized: "Grey")
        }
    }
}

extension TorrentStatusFilter {
    var displayLabel: String {
        switch self {
        case .all: return String(localized: "All Torrents")
        case .downloading: return String(localized: "Downloading")
        case .seeding: return String(localized: "Seeding")
        case .active: return String(localized: "Active")
        case .paused: return String(localized: "Paused")
        case .checking: return String(localized: "Checking")
        case .queued: return String(localized: "Queued")
        case .error: return String(localized: "Error")
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "tray.full"
        case .downloading: return "arrow.down.circle"
        case .seeding: return "arrow.up.circle"
        case .active: return "bolt"
        case .paused: return "pause"
        case .checking: return "arrow.clockwise.circle"
        case .queued: return "clock"
        case .error: return "exclamationmark.triangle"
        }
    }
}

/// ISO-3166 alpha-2 country code → regional-indicator emoji flag, e.g. "NL" →
/// "🇳🇱". Returns nil unless the code is exactly two A–Z letters; macOS
/// renders the pair as the flag glyph.
nonisolated func countryFlagEmoji(for code: String) -> String? {
    let upper = Array(code.uppercased().unicodeScalars)
    guard code.unicodeScalars.count == 2, upper.count == 2,
        upper.allSatisfy({ (65...90).contains($0.value) })
    else { return nil }
    let scalars = upper.compactMap { Unicode.Scalar(0x1F1E6 + $0.value - 0x41) }
    return String(scalars.map(Character.init))
}

extension GeoIPRefreshFrequency {
    var displayLabel: String {
        switch self {
        case .onStartup: return String(localized: "On startup")
        case .daily: return String(localized: "Daily")
        case .weekly: return String(localized: "Weekly")
        case .monthly: return String(localized: "Monthly")
        }
    }
}
