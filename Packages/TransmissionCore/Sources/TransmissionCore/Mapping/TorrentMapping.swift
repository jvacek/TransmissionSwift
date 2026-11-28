// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import TransmissionRPC

/// Normalize a tracker host string into a bare hostname for favicon fetching
/// and display. The RPC returns `trackerStats[].host` as `host:port` (e.g.
/// "tracker.example.org:1337") while `trackers[].announce` is a full URL; both
/// should collapse to just the hostname so the favicon service hits the web
/// server on the standard port rather than the tracker's announce port.
private func trackerHostname(_ host: String) -> String {
    if let url = URL(string: host), url.host != nil {
        return url.host!
    }
    if let url = URL(string: "https://" + host), let hostname = url.host {
        return hostname
    }
    return host
}

extension Torrent {
    public init(wire: WireTorrent) {
        var status = Self.mapStatus(wireStatus: wire.status, error: wire.error, isFinished: wire.isFinished)

        let eta: TimeInterval? = wire.eta > 0 ? TimeInterval(wire.eta) : nil

        // libtransmission reports TR_RATIO_NA (-1) and TR_RATIO_INF (-2) as
        // sentinels for "no meaningful ratio yet". Clamp to the valid range so
        // the model never carries a negative ratio (which would corrupt sorting
        // and the aggregate ratio); the UI renders 0 as an em dash.
        let ratio = max(0, wire.uploadRatio)

        let priority: TorrentPriority
        switch wire.bandwidthPriority {
        case -1: priority = .low
        case 1: priority = .high
        default: priority = .normal
        }

        // Ceiling division: complete torrent with a short last piece → pieceCount, not pieceCount - 1.
        let havePieces =
            wire.pieceSize > 0
            ? Int((wire.haveValid + wire.pieceSize - 1) / wire.pieceSize)
            : 0

        let queuePosition: Int? = wire.queuePosition >= 0 ? wire.queuePosition : nil

        var error: TorrentError? =
            wire.error >= 2 ? .daemon(code: wire.error, message: wire.errorString) : nil

        let primaryTracker: String
        if let stub = wire.trackers?.first {
            // Prefer FQDN from announce URL over sitename (which may be a short name)
            primaryTracker = URL(string: stub.announce)?.host ?? stub.sitename ?? stub.announce
        } else {
            primaryTracker = ""
        }

        // Use rich trackerStats when present (inspector poll); fall back to lightweight stubs.
        let resolvedTrackers: [Tracker]
        if let stats = wire.trackerStats, let stubs = wire.trackers, !stubs.isEmpty {
            // Match stats to stubs by tier to get the real announce URL hostname.
            // Build a lookup: tier -> announce host from stubs.
            var tierToHost: [Int: String] = [:]
            for stub in stubs {
                if tierToHost[stub.tier] == nil,
                    let url = URL(string: stub.announce),
                    let host = url.host
                {
                    tierToHost[stub.tier] = host
                }
            }
            resolvedTrackers = stats.map { stat in
                // stat.host from Transmission RPC is `host:port` (e.g.
                // "tracker.example.org:1337"), not a full URL. Normalize it to
                // a bare hostname so the sidebar/favicon service don't connect
                // to the tracker's announce port.
                let normalized = trackerHostname(stat.host)
                let host = normalized.isEmpty ? (tierToHost[stat.tier] ?? stat.host) : normalized
                return Tracker(stat: stat, host: host)
            }
        } else if let stats = wire.trackerStats {
            // Stats present but no stubs - try to extract host from stat.host
            resolvedTrackers = stats.map { Tracker(stat: $0) }
        } else {
            resolvedTrackers = (wire.trackers ?? []).map { stub in
                // Prefer FQDN from announce URL over sitename (which may be a short name like "flacsfor")
                let host = URL(string: stub.announce)?.host ?? stub.sitename ?? stub.announce
                return Tracker(
                    tier: stub.tier,
                    host: host,
                    announce: stub.announce,
                    announceStatus: .unknown,
                    seedCount: 0,
                    leechCount: 0,
                    downloadCount: 0
                )
            }
        }

        // Transmission only raises the torrent-level `error` for hard failures
        // (tracker rejection, local errors). A tracker that's merely unreachable
        // leaves `error == 0` and gets retried silently — so when every tracker
        // has announced and failed, treat the torrent itself as errored.
        let allTrackersFailed =
            !resolvedTrackers.isEmpty
            && resolvedTrackers.allSatisfy { $0.state == .error }

        if status == .downloading || status == .seeding, allTrackersFailed {
            status = .error
            if error == nil {
                let reasons = Set(
                    resolvedTrackers.compactMap { tracker -> String? in
                        guard case .failed(let reason) = tracker.announceStatus, !reason.isEmpty else { return nil }
                        return reason
                    })
                error = .allTrackersFailed(reasons: reasons.sorted())
            }
        }

        let resolvedFiles: [TorrentFile]
        if let wireFiles = wire.files, let wireStats = wire.fileStats,
            wireFiles.count == wireStats.count
        {
            resolvedFiles = zip(wireFiles, wireStats).enumerated().map { index, pair in
                TorrentFile(file: pair.0, stat: pair.1, index: index)
            }
        } else {
            resolvedFiles = []
        }

        let resolvedPeers: [Peer] = (wire.peers ?? []).map { Peer(wire: $0) }

        // Per-torrent limits ride the list poll now (they back the Limits
        // column group). Seed-mode tri-states collapse to the two the UI
        // exposes, mirroring `TorrentOptions` semantics; missing keys (old
        // daemons, old snapshots) fall back to the struct defaults.
        let options = TorrentOptions(
            honorsSessionLimits: wire.honorsSessionLimits ?? true,
            downloadLimited: wire.downloadLimited ?? false,
            downloadLimitKBps: wire.downloadLimit ?? 2000,
            uploadLimited: wire.uploadLimited ?? false,
            uploadLimitKBps: wire.uploadLimit ?? 500,
            seedRatioLimited: (wire.seedRatioMode ?? 0) == 1,
            seedRatioLimit: wire.seedRatioLimit ?? 2.0,
            seedIdleLimited: (wire.seedIdleMode ?? 0) == 1,
            seedIdleMinutes: wire.seedIdleLimit ?? 30,
            peerLimit: wire.peerLimit ?? 60
        )

        // Transmission 4.0 removed torrent-level seeders/leechers from the RPC
        // ("use trackerStats instead"), so swarm totals are aggregated from
        // the resolved trackers. Sums can double-count peers shared across
        // trackers, but it's the closest the daemon offers to the Seeds/Peers
        // totals other clients show. `peersFrom` is only a discovery-source
        // breakdown, not swarm size — it reads 0 on idle seeds while the
        // swarm is healthy — so it must not feed these columns.
        let seedTotal = resolvedTrackers.reduce(0) { $0 + $1.seedCount }
        let swarmTotal = resolvedTrackers.reduce(0) { $0 + $1.seedCount + $1.leechCount }

        self.init(
            id: wire.id,
            name: wire.name,
            hash: wire.hashString,
            size: wire.totalSize,
            status: status,
            activity: TorrentActivity(wireStatus: wire.status),
            progress: wire.percentDone,
            verifyProgress: wire.recheckProgress ?? 0,
            downloadSpeed: wire.rateDownload,
            uploadSpeed: wire.rateUpload,
            connectedPeerCount: wire.peersConnected,
            peersSendingToUs: wire.peersSendingToUs,
            peersGettingFromUs: wire.peersGettingFromUs,
            webseedsSendingToUs: wire.webseedsSendingToUs ?? 0,
            availablePeerCount: swarmTotal,
            seedCount: seedTotal,
            eta: eta,
            ratio: ratio,
            primaryTracker: primaryTracker,
            downloadFolder: wire.downloadDir,
            addedAt: Date(timeIntervalSince1970: TimeInterval(wire.addedDate)),
            labels: wire.labels ?? [],
            priority: priority,
            pieces: wire.pieceCount,
            pieceSize: wire.pieceSize,
            havePieces: havePieces,
            queuePosition: queuePosition,
            error: error,
            options: options,
            completedAt: wire.doneDate.flatMap { $0 > 0 ? Date(timeIntervalSince1970: TimeInterval($0)) : nil },
            startedAt: wire.startDate.flatMap { $0 > 0 ? Date(timeIntervalSince1970: TimeInterval($0)) : nil },
            secondsDownloading: wire.secondsDownloading ?? 0,
            secondsSeeding: wire.secondsSeeding ?? 0,
            leftUntilDone: wire.leftUntilDone ?? 0,
            sizeWhenDone: wire.sizeWhenDone ?? 0,
            files: resolvedFiles,
            peers: resolvedPeers,
            trackers: resolvedTrackers,
            comment: wire.comment.flatMap { $0.isEmpty ? nil : $0 },
            creator: wire.creator.flatMap { $0.isEmpty ? nil : $0 },
            createdAt: wire.dateCreated.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            isPrivate: wire.isPrivate ?? false,
            downloadedEver: wire.downloadedEver ?? 0,
            uploadedEver: wire.uploadedEver ?? 0,
            lastActivityAt: {
                guard let seconds = wire.activityDate, seconds > 0 else { return nil }
                return Date(timeIntervalSince1970: TimeInterval(seconds))
            }(),
            magnetLink: wire.magnetLink.flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    // Internal so TorrentMappingTests can verify the logic table directly.
    /// The display label. An error wins: the filters read `activity`, so a
    /// torrent with an error still shows under Checking, Downloading etc.
    static func mapStatus(wireStatus: Int, error: Int, isFinished: Bool) -> TorrentStatus {
        if error >= 2 { return .error }
        if isFinished { return .completed }
        switch TorrentActivity(wireStatus: wireStatus) {
        case .stopped: return .paused
        case .verifyQueued, .verifying: return .checking
        case .downloadQueued, .seedQueued: return .queued
        case .downloading: return .downloading
        case .seeding: return .seeding
        }
    }
}

extension TorrentFile {
    init(file: WireFile, stat: WireFileStat, index: Int) {
        let priority: TorrentPriority
        switch stat.priority {
        case -1: priority = .low
        case 1: priority = .high
        default: priority = .normal
        }
        let progress = file.length > 0 ? Double(stat.bytesCompleted) / Double(file.length) : 0
        self.init(
            id: index,
            name: file.name,
            size: file.length,
            progress: progress,
            priority: priority,
            wanted: stat.wanted
        )
    }
}

extension Peer {
    init(wire: WirePeer) {
        self.init(
            ipAddress: wire.address,
            client: wire.clientName,
            countryCode: nil,
            flags: wire.flagStr,
            progress: wire.progress,
            downloadSpeed: wire.rateToClient,
            uploadSpeed: wire.rateToPeer
        )
    }
}

extension Tracker {
    /// `host` overrides the hostname derived from `stat.host`.
    init(stat: WireTrackerStat, host: String? = nil) {
        // stat.host from Transmission RPC is `host:port` (e.g.
        // "tracker.example.org:1337"), not a full URL. Normalise it to a bare
        // hostname for favicon fetching and display.
        self.init(
            tier: stat.tier,
            host: host ?? trackerHostname(stat.host),
            announce: stat.announce,
            announceStatus: TrackerAnnounceStatus(stat: stat),
            seedCount: stat.seederCount,
            leechCount: stat.leecherCount,
            downloadCount: stat.downloadCount
        )
    }
}

extension TrackerAnnounceStatus {
    init(stat: WireTrackerStat) {
        if stat.hasAnnounced && !stat.lastAnnounceSucceeded {
            self = .failed(reason: stat.lastAnnounceResult)
        } else if stat.lastAnnounceSucceeded || stat.announceState == 3 {
            self = .working(
                lastAnnounce: stat.lastAnnounceTime > 0
                    ? Date(timeIntervalSince1970: TimeInterval(stat.lastAnnounceTime)) : nil)
        } else {
            self = stat.hasAnnounced ? .waiting : .notYetAnnounced
        }
    }
}
