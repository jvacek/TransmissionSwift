// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import TransmissionCore

/// In-memory `TorrentService` backed by `MockFixtures`. Mutations advance the
/// state immediately and broadcast to subscribers. Optionally runs a 1-second
/// "tick" that advances downloading torrents toward completion so the UI looks
/// live.
///
/// Used by SwiftUI previews and as the empty no-server placeholder. Tests
/// instantiate it directly and choose whether to `startTicking()`.
public actor MockTorrentService: TorrentService, PollHealthReporting {
    private var state: [Torrent]
    private var continuation: AsyncThrowingStream<[Torrent], Error>.Continuation?
    private var healthContinuation: AsyncStream<PollHealth>.Continuation?
    private var lastHealth: PollHealth = .ok
    private var altSpeed = false
    private var sessionSettingsValue = SessionSettings.sample
    private let downloadDirectoryValue: String?
    private var tickTask: Task<Void, Never>?
    private var torrentsError: Error?
    private var removeError: Error?
    private var startError: Error?
    /// Number of `inspectorData(for:)` calls, so tests can assert how often the
    /// inspector refreshes.
    public private(set) var inspectorFetchCount = 0

    public init(
        initial: [Torrent] = MockFixtures.torrents(),
        downloadDirectory: String? = nil
    ) {
        self.state = initial
        self.downloadDirectoryValue = downloadDirectory
    }

    public func downloadDirectory() async -> String? { downloadDirectoryValue }

    /// When set, `torrents()` throws instead of returning state, letting tests
    /// exercise the "server unreachable" path with no network.
    public func setTorrentsError(_ error: Error?) {
        torrentsError = error
    }

    /// When set, `remove(_:deleteLocalData:)` throws, letting tests exercise the
    /// "removal failed" path.
    public func setRemoveError(_ error: Error?) {
        removeError = error
    }

    /// When set, `start(_:)` throws, letting tests exercise the "resume failed"
    /// path.
    public func setStartError(_ error: Error?) {
        startError = error
    }

    /// Begin a 1-second loop that advances progress on downloading torrents.
    /// Idempotent. Tests typically skip this for deterministic snapshots.
    public func startTicking() {
        guard tickTask == nil else { return }
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                await self?.tick()
            }
        }
    }

    public func stopTicking() {
        tickTask?.cancel()
        tickTask = nil
    }

    /// Advance time by one second. Public so tests can drive the simulation
    /// deterministically.
    public func tick() {
        for index in state.indices {
            advanceDownloadingTorrent(at: index)
        }
        broadcast()
    }

    private func advanceDownloadingTorrent(at index: Int) {
        guard state[index].status == .downloading,
            state[index].downloadSpeed > 0,
            state[index].progress < 1
        else { return }

        let delta = Double(state[index].downloadSpeed) / Double(state[index].size)
        let newProgress = min(1.0, state[index].progress + delta)
        state[index].progress = newProgress
        state[index].havePieces = Int(Double(state[index].pieces) * newProgress)
        if let eta = state[index].eta, eta != .infinity {
            state[index].eta = max(0, eta - 1)
        }
        if newProgress >= 1 {
            state[index].status = .seeding
            state[index].activity = .seeding
            state[index].downloadSpeed = 0
            state[index].eta = .infinity
        }
    }

    private func broadcast() {
        continuation?.yield(state)
    }

    // MARK: - TorrentService

    public func torrents() async throws -> [Torrent] {
        if let torrentsError { throw torrentsError }
        return state
    }

    public func torrentsStream() -> AsyncThrowingStream<[Torrent], Error> {
        let (stream, cont) = AsyncThrowingStream<[Torrent], Error>.makeStream()
        self.continuation = cont
        cont.yield(state)
        return stream
    }

    public func pollHealth() async -> AsyncStream<PollHealth> {
        healthContinuation?.finish()
        let (stream, continuation) = AsyncStream.makeStream(
            of: PollHealth.self, bufferingPolicy: .bufferingNewest(1))
        healthContinuation = continuation
        continuation.yield(lastHealth)
        return stream
    }

    /// Test hook: drives the reconnecting indicator without a network.
    public func reportHealth(_ health: PollHealth) {
        lastHealth = health
        healthContinuation?.yield(health)
    }

    public func start(_ ids: [Torrent.ID]) async throws {
        if let startError { throw startError }
        let set = Set(ids)
        for index in state.indices where set.contains(state[index].id) {
            guard state[index].isStopped || state[index].status == .queued else { continue }
            let isDone = state[index].progress >= 1
            state[index].status = isDone ? .seeding : .downloading
            state[index].activity = isDone ? .seeding : .downloading
        }
        broadcast()
    }

    public func stop(_ ids: [Torrent.ID]) async throws {
        let set = Set(ids)
        for index in state.indices where set.contains(state[index].id) {
            state[index].status = .paused
            state[index].activity = .stopped
            state[index].downloadSpeed = 0
            state[index].uploadSpeed = 0
            state[index].eta = nil
        }
        broadcast()
    }

    public func remove(_ ids: [Torrent.ID], deleteLocalData: Bool) async throws {
        if let removeError { throw removeError }
        let set = Set(ids)
        state.removeAll { set.contains($0.id) }
        broadcast()
    }

    public func verify(_ ids: [Torrent.ID]) async throws {
        let set = Set(ids)
        for index in state.indices where set.contains(state[index].id) {
            state[index].status = .checking
            state[index].activity = .verifying
            state[index].downloadSpeed = 0
            state[index].uploadSpeed = 0
        }
        broadcast()
    }

    public func reannounce(_ ids: [Torrent.ID]) async throws {
        let set = Set(ids)
        for index in state.indices where set.contains(state[index].id) {
            for trackerIndex in state[index].trackers.indices {
                state[index].trackers[trackerIndex].announceStatus = .working(lastAnnounce: .now)
            }
        }
        broadcast()
    }

    public func setFilesWanted(_ id: Torrent.ID, fileIDs: [TorrentFile.ID], wanted: Bool)
        async throws
    {
        guard let index = state.firstIndex(where: { $0.id == id }) else { return }
        let set = Set(fileIDs)
        for fileIndex in state[index].files.indices
        where set.contains(state[index].files[fileIndex].id) {
            state[index].files[fileIndex].wanted = wanted
        }
        broadcast()
    }

    public func setFilePriority(
        _ id: Torrent.ID, fileIDs: [TorrentFile.ID], priority: TorrentPriority
    ) async throws {
        guard let index = state.firstIndex(where: { $0.id == id }) else { return }
        let set = Set(fileIDs)
        for fileIndex in state[index].files.indices
        where set.contains(state[index].files[fileIndex].id) {
            state[index].files[fileIndex].priority = priority
        }
        broadcast()
    }

    public func setPriority(_ ids: [Torrent.ID], priority: TorrentPriority) async throws {
        let set = Set(ids)
        for index in state.indices where set.contains(state[index].id) {
            state[index].priority = priority
        }
        broadcast()
    }

    public func setOptions(_ id: Torrent.ID, options: TorrentOptions) async throws {
        guard let index = state.firstIndex(where: { $0.id == id }) else { return }
        state[index].options = options
        broadcast()
    }

    public func setSpeedLimits(_ ids: [Torrent.ID], _ patch: TorrentSpeedLimitPatch) async throws {
        let set = Set(ids)
        for index in state.indices where set.contains(state[index].id) {
            if let value = patch.downloadLimited { state[index].options.downloadLimited = value }
            if let value = patch.downloadLimitKBps { state[index].options.downloadLimitKBps = value }
            if let value = patch.uploadLimited { state[index].options.uploadLimited = value }
            if let value = patch.uploadLimitKBps { state[index].options.uploadLimitKBps = value }
        }
        broadcast()
    }

    public func setLabels(_ ids: [Torrent.ID], labels: [String]) async throws {
        let set = Set(ids)
        for index in state.indices where set.contains(state[index].id) {
            state[index].labels = labels
        }
        broadcast()
    }

    public func setTrackerList(_ id: Torrent.ID, to list: String) async throws {
        guard let index = state.firstIndex(where: { $0.id == id }) else { return }
        let existing = state[index].trackers
        var tier = 0
        var tierHasEntries = false
        var updated: [Tracker] = []
        for rawLine in list.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                // A blank line closes a tier; a leading or doubled one doesn't
                // start an empty one (same rule as the daemon's parser).
                if tierHasEntries {
                    tier += 1
                    tierHasEntries = false
                }
                continue
            }
            if var kept = existing.first(where: { $0.announce == line }) {
                kept.tier = tier
                updated.append(kept)
            } else {
                updated.append(
                    Tracker(
                        tier: tier,
                        host: URL(string: line)?.host ?? line,
                        announce: line,
                        announceStatus: .notYetAnnounced,
                        seedCount: 0,
                        leechCount: 0,
                        downloadCount: 0
                    ))
            }
            tierHasEntries = true
        }
        state[index].trackers = updated
        broadcast()
    }

    public func setLocation(_ ids: [Torrent.ID], location: String, move: Bool) async throws {
        let set = Set(ids)
        for index in state.indices where set.contains(state[index].id) {
            state[index].downloadFolder = location
        }
        broadcast()
    }

    public func renamePath(_ id: Torrent.ID, path: String, newName: String) async throws {
        guard let index = state.firstIndex(where: { $0.id == id }) else { return }
        if state[index].name == path {
            state[index].name = newName
        } else if let fileIndex = state[index].files.firstIndex(where: { $0.name == path }) {
            state[index].files[fileIndex].name = newName
        }
        broadcast()
    }

    public func setAlternativeSpeedEnabled(_ enabled: Bool) async throws {
        altSpeed = enabled
        sessionSettingsValue.altSpeedEnabled = enabled
    }

    public func isAlternativeSpeedEnabled() async -> Bool { altSpeed }

    public func sessionSettings() async -> SessionSettings? { sessionSettingsValue }

    public func applySessionSettings(_ patch: SessionSettingsPatch) async throws {
        let updated = try? Self.updating(sessionSettingsValue, with: patch)
        if let updated { sessionSettingsValue = updated }
    }

    public func isPortOpen() async -> Bool? { true }

    /// Applies a patch as a full struct replacement, for cases where a store
    /// holds the current value and the patch carries only the changed fields.
    private static func updating(_ base: SessionSettings, with patch: SessionSettingsPatch)
        throws -> SessionSettings
    {
        var value = base
        value.downLimited = patch.downLimited ?? value.downLimited
        value.downLimitKBps = patch.downLimitKBps ?? value.downLimitKBps
        value.upLimited = patch.upLimited ?? value.upLimited
        value.upLimitKBps = patch.upLimitKBps ?? value.upLimitKBps
        value.altSpeedEnabled = patch.altSpeedEnabled ?? value.altSpeedEnabled
        value.altSpeedDownKBps = patch.altSpeedDownKBps ?? value.altSpeedDownKBps
        value.altSpeedUpKBps = patch.altSpeedUpKBps ?? value.altSpeedUpKBps
        value.altSpeedTimeEnabled = patch.altSpeedTimeEnabled ?? value.altSpeedTimeEnabled
        value.altSpeedTimeBeginMinutes = patch.altSpeedTimeBeginMinutes ?? value.altSpeedTimeBeginMinutes
        value.altSpeedTimeEndMinutes = patch.altSpeedTimeEndMinutes ?? value.altSpeedTimeEndMinutes
        value.altSpeedTimeDayMask = patch.altSpeedTimeDayMask ?? value.altSpeedTimeDayMask
        value.peerPort = patch.peerPort ?? value.peerPort
        value.peerPortRandomOnStart = patch.peerPortRandomOnStart ?? value.peerPortRandomOnStart
        value.portForwardingEnabled = patch.portForwardingEnabled ?? value.portForwardingEnabled
        value.encryption = patch.encryption ?? value.encryption
        value.blocklistEnabled = patch.blocklistEnabled ?? value.blocklistEnabled
        value.blocklistURL = patch.blocklistURL ?? value.blocklistURL
        value.pexEnabled = patch.pexEnabled ?? value.pexEnabled
        value.dhtEnabled = patch.dhtEnabled ?? value.dhtEnabled
        value.utpEnabled = patch.utpEnabled ?? value.utpEnabled
        value.lpdEnabled = patch.lpdEnabled ?? value.lpdEnabled
        value.downloadQueueEnabled = patch.downloadQueueEnabled ?? value.downloadQueueEnabled
        value.downloadQueueSize = patch.downloadQueueSize ?? value.downloadQueueSize
        value.seedQueueEnabled = patch.seedQueueEnabled ?? value.seedQueueEnabled
        value.seedQueueSize = patch.seedQueueSize ?? value.seedQueueSize
        value.queueStalledEnabled = patch.queueStalledEnabled ?? value.queueStalledEnabled
        value.queueStalledMinutes = patch.queueStalledMinutes ?? value.queueStalledMinutes
        value.seedRatioLimited = patch.seedRatioLimited ?? value.seedRatioLimited
        value.seedRatioLimit = patch.seedRatioLimit ?? value.seedRatioLimit
        value.idleSeedingLimitEnabled = patch.idleSeedingLimitEnabled ?? value.idleSeedingLimitEnabled
        value.idleSeedingLimitMinutes = patch.idleSeedingLimitMinutes ?? value.idleSeedingLimitMinutes
        value.downloadDirectory = patch.downloadDirectory ?? value.downloadDirectory
        return value
    }

    public func inspectorData(for id: Torrent.ID) async throws -> Torrent {
        inspectorFetchCount += 1
        guard let torrent = state.first(where: { $0.id == id }) else {
            struct NotFound: Error {}
            throw NotFound()
        }
        return torrent
    }

    public func add(
        fileURL: URL?,
        linkURL: String?,
        destination: String,
        labels: [String],
        priority: TorrentPriority,
        startWhenAdded: Bool,
        files addFiles: [TorrentAddFile]
    ) async throws {
        let name: String
        if let url = fileURL {
            name = url.deletingPathExtension().lastPathComponent
        } else if let magnet = linkURL {
            let params = magnet.dropFirst("magnet:?".count).components(separatedBy: "&")
            let raw = params.first(where: { $0.hasPrefix("dn=") })
                .flatMap { $0.dropFirst(3).removingPercentEncoding }
            name = raw ?? "New Torrent"
        } else {
            name = "New Torrent"
        }
        let files = addFiles.map {
            TorrentFile(
                id: $0.index,
                name: $0.pathString,
                size: $0.length,
                progress: 0,
                priority: $0.priority,
                wanted: $0.wanted)
        }
        let newID = (state.map(\.id).max() ?? 0) + 1
        let torrent = Torrent(
            id: newID,
            name: name,
            hash: String(format: "%040x", newID),
            size: files.isEmpty ? 1_073_741_824 : files.reduce(0) { $0 + $1.size },
            status: startWhenAdded ? .downloading : .paused,
            progress: 0,
            downloadSpeed: startWhenAdded ? 2_097_152 : 0,
            uploadSpeed: 0,
            connectedPeerCount: startWhenAdded ? 12 : 0,
            availablePeerCount: startWhenAdded ? 24 : 0,
            seedCount: startWhenAdded ? 8 : 0,
            eta: startWhenAdded ? 512 : nil,
            ratio: 0,
            primaryTracker: "tracker.example.com",
            downloadFolder: destination,
            addedAt: Date(),
            labels: labels.filter { !$0.isEmpty },
            priority: priority,
            pieces: 2048,
            pieceSize: 512 * 1024,
            havePieces: 0,
            files: files
        )
        state.append(torrent)
        broadcast()
    }
}
