// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

extension String {
    /// Normalize a download-dir path for display and comparison: drop a single
    /// trailing slash while preserving the root "/".
    public var normalizedDownloadPath: String {
        guard count > 1, last == "/" else { return self }
        return String(dropLast())
    }
}

/// Folder-filter identity. The `defaultFolderName` sentinel is the relative
/// path (empty) produced for torrents sitting directly in the default download
/// directory, and drives the sidebar's dedicated "Default Folder" row.
public enum FolderFilter {
    public static let defaultFolderName = ""
}

/// Label-filter identity. The `noLabelName` sentinel drives the sidebar's
/// "No label" row — torrents carrying no labels. The null character can never
/// be a real label (untypable, and Transmission never transmits it), so the
/// sentinel can't collide with an actual label name.
public enum LabelFilter {
    public static let noLabelName = "\u{0}"
}

/// Return `folder` relative to `base`, or `folder` unchanged when it isn't
/// nested under `base` or `base` is nil. Trailing slashes are normalised first.
public func relativeDownloadFolder(_ folder: String, relativeTo base: String?) -> String {
    let path = folder.normalizedDownloadPath
    guard let base, !base.isEmpty else { return path }
    let basePath = base.normalizedDownloadPath
    if path == basePath { return FolderFilter.defaultFolderName }
    if path.hasPrefix(basePath + "/") {
        return String(path.dropFirst(basePath.count + 1))
    }
    return path
}

/// Sidebar row identity. The store keeps a set of these so separate sections
/// can be selected together while still enforcing one selection per section.
public enum SidebarFilter: Hashable, Sendable {
    case status(TorrentStatusFilter)
    case tracker(host: String)
    case folder(name: String)
    case label(name: String)
}

extension SidebarFilter {
    public enum Group: Hashable, Sendable {
        case status, tracker, folder, label
    }

    public var group: Group {
        switch self {
        case .status: return .status
        case .tracker: return .tracker
        case .folder: return .folder
        case .label: return .label
        }
    }
}

/// Composable torrent filter state. Empty facet sets mean "match all" for that
/// facet, so selecting a tracker and a label narrows with AND semantics.
public struct TorrentFilterSelection: Hashable, Sendable {
    public var statuses: Set<TorrentStatusFilter>
    public var trackers: Set<String>
    public var folders: Set<String>
    public var labels: Set<String>

    public init(
        statuses: Set<TorrentStatusFilter> = [.all],
        trackers: Set<String> = [],
        folders: Set<String> = [],
        labels: Set<String> = []
    ) {
        self.statuses = statuses
        self.trackers = trackers
        self.folders = folders
        self.labels = labels
    }

    public init(sidebarFilters: Set<SidebarFilter>) {
        self.init()
        for filter in sidebarFilters {
            switch filter {
            case .status(let status):
                setStatus(status)
            case .tracker(let host):
                trackers = [host]
            case .folder(let name):
                folders = [name]
            case .label(let name):
                labels = [name]
            }
        }
    }

    public var hasFacetFilters: Bool {
        !trackers.isEmpty || !folders.isEmpty || !labels.isEmpty
    }

    public mutating func setStatus(_ status: TorrentStatusFilter) {
        statuses = status == .all ? [.all] : [status]
    }

    public mutating func toggleTracker(_ host: String) {
        toggle(host, in: &trackers)
    }

    public mutating func toggleFolder(_ name: String) {
        toggle(name, in: &folders)
    }

    public mutating func toggleLabel(_ name: String) {
        toggle(name, in: &labels)
    }

    public mutating func clearFacets() {
        trackers = []
        folders = []
        labels = []
    }

    public mutating func reset() {
        statuses = [.all]
        clearFacets()
    }

    public func matches(_ torrent: Torrent, relativeTo downloadDirectory: String? = nil) -> Bool {
        matchesStatus(torrent)
            && (trackers.isEmpty || trackers.contains(torrent.primaryTracker))
            && (folders.isEmpty
                || folders.contains(relativeDownloadFolder(torrent.downloadFolder, relativeTo: downloadDirectory)))
            && matchesLabel(torrent)
    }

    private func matchesLabel(_ torrent: Torrent) -> Bool {
        guard !labels.isEmpty else { return true }
        if labels.contains(LabelFilter.noLabelName), torrent.labels.isEmpty { return true }
        let named = labels.filter { $0 != LabelFilter.noLabelName }
        return !named.isEmpty && named.contains(where: torrent.labels.contains)
    }

    private func matchesStatus(_ torrent: Torrent) -> Bool {
        statuses.isEmpty
            || statuses.contains(.all)
            || statuses.contains(where: { $0.matches(torrent) })
    }

    private func toggle(_ value: String, in values: inout Set<String>) {
        if values.contains(value) {
            values.remove(value)
        } else {
            values.insert(value)
        }
    }
}

/// The status-section rows in the sidebar. `.all` matches every torrent;
/// `.active` matches torrents with a live transfer (a peer or webseed moving
/// data in either direction) or being verified — the same meaning the
/// Transmission web client gives "Active". Idle seeds, stalled downloads and
/// the verify queue are not active.
///
/// Every row except Error reads the daemon's `activity`, so the buckets
/// overlap the way Transmission's web client does: an errored torrent also
/// shows under what it is doing, and a torrent stopped at its seed limit
/// shows under Paused. `.checking` covers the verify queue too; `.queued` is
/// transfer waits only.
public enum TorrentStatusFilter: String, Hashable, Sendable, CaseIterable, Codable {
    case all, downloading, seeding, active, paused, checking, queued, error
}

extension TorrentStatusFilter {
    /// True when `torrent` belongs in this status bucket.
    public func matches(_ torrent: Torrent) -> Bool {
        switch self {
        case .all: return true
        case .active: return torrent.isActive
        case .downloading: return torrent.activity == .downloading
        case .seeding: return torrent.activity == .seeding
        case .paused: return torrent.isStopped
        case .checking: return torrent.activity.isVerify
        case .queued: return torrent.activity == .downloadQueued || torrent.activity == .seedQueued
        case .error: return torrent.status == .error
        }
    }
}

/// Counts shown next to each sidebar row. Recomputed whenever the torrent
/// list changes. Cheap — linear in the number of torrents, no allocations
/// the UI side needs to care about.
public struct FilterFacets: Sendable, Hashable {
    public var statusCounts: [TorrentStatusFilter: Int]
    public var trackers: [FacetEntry]
    public var folders: [FacetEntry]
    public var labels: [FacetEntry]
    /// Torrents carrying no labels. Backs the sidebar's "No label" row, which
    /// only renders once at least one named label exists.
    public var noLabelCount: Int

    public init(torrents: [Torrent], downloadDirectory: String? = nil) {
        var statuses: [TorrentStatusFilter: Int] = [:]
        for filter in TorrentStatusFilter.allCases {
            statuses[filter] = torrents.lazy.filter(filter.matches).count
        }
        self.statusCounts = statuses
        self.trackers = Self.entries(torrents.map(\.primaryTracker))
        self.folders = Self.folderEntries(torrents.map(\.downloadFolder), relativeTo: downloadDirectory)
        self.labels = Self.entries(torrents.flatMap(\.labels))
        self.noLabelCount = torrents.lazy.filter { $0.labels.isEmpty }.count
    }

    private static func entries(_ values: [String]) -> [FacetEntry] {
        Dictionary(grouping: values, by: { $0 })
            .map { FacetEntry(name: $0.key, count: $0.value.count) }
            .sorted { lhs, rhs in
                lhs.count != rhs.count
                    ? lhs.count > rhs.count
                    : lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    /// Folder rollup: paths are normalised and made relative to the default
    /// download directory, then sorted alphabetically (the empty relative path
    /// for torrents in the default directory sorts first).
    private static func folderEntries(_ folders: [String], relativeTo base: String?) -> [FacetEntry] {
        Dictionary(grouping: folders, by: { relativeDownloadFolder($0, relativeTo: base) })
            .map { FacetEntry(name: $0.key, count: $0.value.count) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

public struct FacetEntry: Identifiable, Hashable, Sendable {
    public var name: String
    public var count: Int
    public var id: String { name }

    public init(name: String, count: Int) {
        self.name = name
        self.count = count
    }
}

extension Sequence where Element == Torrent {
    /// Apply the sidebar filter state to the sequence.
    public func filtered(by filter: TorrentFilterSelection, relativeTo downloadDirectory: String? = nil) -> [Torrent] {
        self.filter { filter.matches($0, relativeTo: downloadDirectory) }
    }

    /// Case-insensitive substring match against the torrent name.
    /// Empty query returns the full sequence unchanged.
    public func searched(_ query: String) -> [Torrent] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return Array(self) }
        return self.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }
}

extension Torrent {
    /// Sortable key for the ETA column. nil (paused/error/queued) and .infinity
    /// (seeding forever) both sort to the bottom.
    public var etaSortKey: TimeInterval { eta ?? .infinity }

    /// Sortable key for the Label column.
    public var labelSortKey: String { labels.joined(separator: ", ") }

    /// Sortable key for the Error column: the daemon's own wording, so it
    /// doesn't depend on the app's copy.
    public var errorSortKey: String {
        switch error {
        case nil: ""
        case .daemon(let code, let message): message.isEmpty ? String(code) : message
        case .allTrackersFailed(let reasons): reasons.joined(separator: "\n")
        }
    }

    /// Sortable key for the Queue column.
    public var queuePositionSortKey: Int { queuePosition ?? Int.max }

    /// Sortable keys for the optional date columns. Missing dates (incomplete /
    /// never started / never active) sort to the bottom in both directions.
    public var completedAtSortKey: Date { completedAt ?? .distantFuture }
    public var startedAtSortKey: Date { startedAt ?? .distantFuture }
    public var lastActivityAtSortKey: Date { lastActivityAt ?? .distantFuture }

    /// Sortable keys for the limit columns. Unlimited sorts below any explicit
    /// limit when ascending, so capped torrents group together at the top.
    public var downloadLimitSortKey: Int { options.downloadLimited ? options.downloadLimitKBps : Int.max }
    public var uploadLimitSortKey: Int { options.uploadLimited ? options.uploadLimitKBps : Int.max }
    public var seedRatioLimitSortKey: Double { options.seedRatioLimited ? options.seedRatioLimit : .infinity }
    public var seedIdleLimitSortKey: Int { options.seedIdleLimited ? options.seedIdleMinutes : Int.max }
}
