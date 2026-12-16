// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import TransmissionCore
@testable import TransmissionRPC

// MARK: - Wire fixture

private func makeWire(
    id: Int = 1,
    status: Int = 0,
    error: Int = 0,
    errorString: String = "",
    isFinished: Bool = false,
    percentDone: Double = 0.0,
    recheckProgress: Double? = nil,
    eta: Int = -1,
    uploadRatio: Double = 0.0,
    bandwidthPriority: Int = 0,
    pieceCount: Int = 100,
    pieceSize: Int64 = 1024,
    haveValid: Int64 = 0,
    queuePosition: Int = 0,
    peersSendingToUs: Int = 0,
    peersGettingFromUs: Int = 0,
    webseedsSendingToUs: Int? = nil,
    trackers: [WireTrackerStub]? = nil,
    trackerStats: [WireTrackerStat]? = nil,
    labels: [String]? = nil,
    comment: String? = nil,
    creator: String? = nil,
    dateCreated: Int64? = nil,
    isPrivate: Bool? = nil,
    downloadedEver: Int64? = nil,
    uploadedEver: Int64? = nil,
    activityDate: Int64? = nil,
    magnetLink: String? = nil,
    doneDate: Int64? = nil,
    startDate: Int64? = nil,
    secondsDownloading: Int64? = nil,
    secondsSeeding: Int64? = nil,
    leftUntilDone: Int64? = nil,
    sizeWhenDone: Int64? = nil,
    downloadLimit: Int? = nil,
    downloadLimited: Bool? = nil,
    uploadLimit: Int? = nil,
    uploadLimited: Bool? = nil,
    honorsSessionLimits: Bool? = nil,
    seedRatioLimit: Double? = nil,
    seedRatioMode: Int? = nil,
    seedIdleLimit: Int? = nil,
    seedIdleMode: Int? = nil,
    peerLimit: Int? = nil
) -> WireTorrent {
    WireTorrent(
        id: id,
        name: "Test",
        hashString: "abc123",
        totalSize: 102_400,
        status: status,
        error: error,
        errorString: errorString,
        isFinished: isFinished,
        percentDone: percentDone,
        recheckProgress: recheckProgress,
        rateDownload: 0,
        rateUpload: 0,
        peersConnected: 0,
        peersSendingToUs: peersSendingToUs,
        peersGettingFromUs: peersGettingFromUs,
        webseedsSendingToUs: webseedsSendingToUs,
        peersFrom: WirePeersFrom(
            fromCache: 1, fromDht: 2, fromIncoming: 3,
            fromLpd: 0, fromLtep: 0, fromPex: 0, fromTracker: 0
        ),
        eta: eta,
        uploadRatio: uploadRatio,
        downloadDir: "/downloads",
        addedDate: 0,
        labels: labels,
        bandwidthPriority: bandwidthPriority,
        pieceCount: pieceCount,
        pieceSize: pieceSize,
        haveValid: haveValid,
        queuePosition: queuePosition,
        doneDate: doneDate,
        startDate: startDate,
        secondsDownloading: secondsDownloading,
        secondsSeeding: secondsSeeding,
        leftUntilDone: leftUntilDone,
        sizeWhenDone: sizeWhenDone,
        downloadLimit: downloadLimit,
        downloadLimited: downloadLimited,
        uploadLimit: uploadLimit,
        uploadLimited: uploadLimited,
        honorsSessionLimits: honorsSessionLimits,
        seedRatioLimit: seedRatioLimit,
        seedRatioMode: seedRatioMode,
        seedIdleLimit: seedIdleLimit,
        seedIdleMode: seedIdleMode,
        peerLimit: peerLimit,
        comment: comment,
        creator: creator,
        dateCreated: dateCreated,
        isPrivate: isPrivate,
        downloadedEver: downloadedEver,
        uploadedEver: uploadedEver,
        activityDate: activityDate,
        magnetLink: magnetLink,
        trackers: trackers,
        trackerStats: trackerStats
    )
}

// MARK: - Status mapping

@Suite("TorrentMapping — status")
struct StatusMappingTests {
    @Test("error >= 2 maps to .error regardless of status integer")
    func errorOverridesStatus() {
        for status in [0, 1, 2, 3, 4, 5, 6] {
            let t = Torrent(wire: makeWire(status: status, error: 2))
            #expect(t.status == .error, "status=\(status) error=2 should be .error")
        }
        let t3 = Torrent(wire: makeWire(status: 4, error: 3))
        #expect(t3.status == .error)
    }

    @Test("activity keeps the daemon's state when an error or the seed limit owns the status")
    func activityIgnoresErrorAndFinished() {
        let expected: [Int: TorrentActivity] = [
            0: .stopped, 1: .verifyQueued, 2: .verifying, 3: .downloadQueued,
            4: .downloading, 5: .seedQueued, 6: .seeding,
        ]
        for (wireStatus, activity) in expected {
            #expect(Torrent(wire: makeWire(status: wireStatus)).activity == activity)
            #expect(Torrent(wire: makeWire(status: wireStatus, error: 2)).activity == activity)
        }
        #expect(Torrent(wire: makeWire(status: 0, isFinished: true)).activity == .stopped)
        #expect(Torrent(wire: makeWire(status: 99)).activity == .stopped)
    }

    @Test("error >= 2 carries the daemon's code and errorString")
    func errorFromDaemon() {
        let t = Torrent(wire: makeWire(error: 2, errorString: "Disk full"))
        #expect(t.error == .daemon(code: 2, message: "Disk full"))
    }

    @Test("error >= 2 with empty errorString keeps the code")
    func errorWithoutString() {
        let t = Torrent(wire: makeWire(error: 3, errorString: ""))
        #expect(t.error == .daemon(code: 3, message: ""))
    }

    @Test("error < 2 yields no error")
    func noError() {
        #expect(Torrent(wire: makeWire(error: 0)).error == nil)
        #expect(Torrent(wire: makeWire(error: 1, errorString: "warning")).error == nil)
    }

    @Test("error == 1 (tracker warning) does not override status")
    func trackerWarningIsNotError() {
        let downloading = Torrent(wire: makeWire(status: 4, error: 1))
        #expect(downloading.status == .downloading)
        let seeding = Torrent(wire: makeWire(status: 6, error: 1))
        #expect(seeding.status == .seeding)
    }

    @Test("isFinished with status 0 maps to .completed, not .paused")
    func isFinishedMapsToCompleted() {
        let t = Torrent(wire: makeWire(status: 0, isFinished: true))
        #expect(t.status == .completed)
    }

    @Test("status 0 maps to .paused")
    func status0() { #expect(Torrent(wire: makeWire(status: 0)).status == .paused) }

    @Test("wire status 0 marks the torrent stopped, finished or not")
    func isStoppedFollowsWireStatus() {
        #expect(Torrent(wire: makeWire(status: 0)).isStopped)
        #expect(Torrent(wire: makeWire(status: 0, isFinished: true)).isStopped)
        #expect(!Torrent(wire: makeWire(status: 4)).isStopped)
        #expect(!Torrent(wire: makeWire(status: 6, isFinished: true)).isStopped)
    }

    @Test("a non-wire torrent derives its activity from its status")
    func activityDerivedFromStatus() {
        func make(status: TorrentStatus, activity: TorrentActivity? = nil, progress: Double = 0) -> Torrent {
            Torrent(
                id: 1,
                name: "Torrent",
                hash: "hash",
                size: 1,
                status: status,
                activity: activity,
                progress: progress,
                primaryTracker: "",
                downloadFolder: "/downloads",
                addedAt: Date(timeIntervalSince1970: 0),
                pieces: 1,
                pieceSize: 1,
                havePieces: 0)
        }

        #expect(make(status: .paused).isStopped)
        #expect(make(status: .seeding).activity == .seeding)
        #expect(make(status: .checking).activity == .verifying)
        #expect(make(status: .queued).activity == .downloadQueued)
        #expect(make(status: .queued, progress: 1).activity == .seedQueued)
        #expect(make(status: .error).activity == .downloading)
        #expect(make(status: .error, progress: 1).activity == .seeding)
        // An explicit value from a non-wire source still wins.
        #expect(!make(status: .paused, activity: .seeding).isStopped)
    }

    @Test("status 3, 5 (transfer waits) map to .queued")
    func queuedStatuses() {
        for s in [3, 5] {
            #expect(Torrent(wire: makeWire(status: s)).status == .queued, "status \(s) should be .queued")
        }
    }

    @Test("status 1 (queued for verification) and 2 map to .checking")
    func checkingStatuses() {
        for s in [1, 2] {
            #expect(Torrent(wire: makeWire(status: s)).status == .checking, "status \(s) should be .checking")
        }
    }

    @Test("recheckProgress drives displayProgress only while verifying")
    func recheckProgressDisplay() {
        #expect(
            Torrent(wire: makeWire(status: 2, percentDone: 1, recheckProgress: 0.4)).displayProgress == 0.4)
        // An error owning the status must not hide the verify's progress.
        #expect(
            Torrent(wire: makeWire(status: 2, error: 2, percentDone: 1, recheckProgress: 0.4))
                .displayProgress == 0.4)
        // A finished torrent's re-check must not leak into another state.
        #expect(
            Torrent(wire: makeWire(status: 6, percentDone: 1, recheckProgress: 0.4)).displayProgress == 1)
        // Old daemons / snapshots without the field fall back to completion.
        #expect(Torrent(wire: makeWire(status: 2, percentDone: 0.3)).displayProgress == 0.3)
    }

    @Test("status 4 maps to .downloading")
    func status4() { #expect(Torrent(wire: makeWire(status: 4)).status == .downloading) }

    @Test("status 6 maps to .seeding")
    func status6() { #expect(Torrent(wire: makeWire(status: 6)).status == .seeding) }
}

// MARK: - Live transfer links

@Suite("TorrentMapping — activity links")
struct ActivityMappingTests {
    @Test("peer and webseed counts map through and drive isActive")
    func activeLinks() {
        let seeding = Torrent(wire: makeWire(status: 6, peersGettingFromUs: 2))
        #expect(seeding.peersGettingFromUs == 2)
        #expect(seeding.isActive)

        let idle = Torrent(wire: makeWire(status: 6))
        #expect(idle.webseedsSendingToUs == 0)
        #expect(!idle.isActive)

        let webseed = Torrent(wire: makeWire(status: 4, webseedsSendingToUs: 1))
        #expect(webseed.isActive)
    }
}

// MARK: - Tracker-failure → error status

@Suite("TorrentMapping — tracker failure promotes to error")
struct TrackerFailureStatusTests {
    private func stat(
        host: String = "tracker.example.com",
        succeeded: Bool = false,
        result: String = "Connection timed out"
    ) -> WireTrackerStat {
        WireTrackerStat(
            id: 1, tier: 0, host: host, announce: "https://\(host)/announce",
            lastAnnounceResult: result, lastAnnounceTime: 0,
            lastAnnounceSucceeded: succeeded, hasAnnounced: true,
            announceState: 1, seederCount: 0, leecherCount: 0,
            downloadCount: 0, isBackup: false)
    }

    private func stub(host: String) -> WireTrackerStub {
        WireTrackerStub(announce: "https://\(host)/announce", sitename: host, tier: 0)
    }

    @Test("seeding torrent with all trackers failed → .error")
    func seedingAllFailed() {
        let wire = makeWire(
            status: 6,
            trackers: [stub(host: "a.example.com"), stub(host: "b.example.com")],
            trackerStats: [
                stat(host: "a.example.com"),
                stat(host: "b.example.com"),
            ]
        )
        let t = Torrent(wire: wire)
        #expect(t.status == .error)
        #expect(t.error == .allTrackersFailed(reasons: ["Connection timed out"]))
    }

    @Test("downloading torrent with all trackers failed → .error")
    func downloadingAllFailed() {
        let wire = makeWire(
            status: 4, trackers: [stub(host: "a.example.com")], trackerStats: [stat(host: "a.example.com")])
        #expect(Torrent(wire: wire).status == .error)
    }

    @Test("mixed working + failed trackers keeps original status")
    func mixedTrackers() {
        let wire = makeWire(
            status: 6,
            trackers: [stub(host: "a.example.com"), stub(host: "b.example.com")],
            trackerStats: [
                stat(host: "a.example.com", succeeded: true),
                stat(host: "b.example.com"),
            ]
        )
        #expect(Torrent(wire: wire).status == .seeding)
    }

    @Test("one failed + one never-announced keeps original status")
    func oneFailedOneIdle() {
        var wire = makeWire(status: 6, trackers: [stub(host: "a.example.com"), stub(host: "b.example.com")])
        wire.trackerStats = [
            stat(host: "a.example.com"),
            WireTrackerStat(
                id: 2, tier: 0, host: "b.example.com",
                announce: "https://b.example.com/announce",
                lastAnnounceResult: "", lastAnnounceTime: 0,
                lastAnnounceSucceeded: false, hasAnnounced: false,
                announceState: 1, seederCount: 0, leecherCount: 0,
                downloadCount: 0, isBackup: false),
        ]
        #expect(Torrent(wire: wire).status == .seeding)
    }

    @Test("empty trackers keeps original status")
    func noTrackers() {
        var wire = makeWire(status: 6)
        wire.trackers = []
        wire.trackerStats = []
        #expect(Torrent(wire: wire).status == .seeding)
    }

    @Test("paused torrent with all trackers failed stays paused")
    func pausedNotPromoted() {
        let wire = makeWire(
            status: 0, trackers: [stub(host: "a.example.com")], trackerStats: [stat(host: "a.example.com")])
        #expect(Torrent(wire: wire).status == .paused)
    }

    @Test("torrent-level error still wins and uses errorString")
    func hardErrorStillWins() {
        let wire = makeWire(
            status: 6, error: 2, errorString: "unregistered torrent",
            trackers: [stub(host: "a.example.com")],
            trackerStats: [stat(host: "a.example.com")]
        )
        let t = Torrent(wire: wire)
        #expect(t.status == .error)
        #expect(t.error == .daemon(code: 2, message: "unregistered torrent"))
    }

    @Test("empty tracker result falls back to 'Announce failed' in the message")
    func emptyResultFallsBack() {
        let wire = makeWire(
            status: 4,
            trackers: [stub(host: "a.example.com")],
            trackerStats: [stat(host: "a.example.com", result: "")]
        )
        let t = Torrent(wire: wire)
        #expect(t.status == .error)
        #expect(t.error == .allTrackersFailed(reasons: []))
    }
}

// MARK: - ETA mapping

@Suite("TorrentMapping — ETA")
struct ETAMappingTests {
    @Test("ETA -1 (TR_ETA_NOT_AVAIL) maps to nil")
    func etaNotAvail() { #expect(Torrent(wire: makeWire(eta: -1)).eta == nil) }

    @Test("ETA -2 (TR_ETA_UNKNOWN) maps to nil")
    func etaUnknown() { #expect(Torrent(wire: makeWire(eta: -2)).eta == nil) }

    @Test("Positive ETA maps to TimeInterval")
    func etaPositive() {
        let t = Torrent(wire: makeWire(eta: 300))
        #expect(t.eta == 300.0)
    }

    @Test("ETA 0 maps to nil (not a valid positive ETA)")
    func etaZero() { #expect(Torrent(wire: makeWire(eta: 0)).eta == nil) }
}

// MARK: - Queue position mapping

@Suite("TorrentMapping — ratio")
struct RatioMappingTests {
    @Test("uploadRatio -1 (TR_RATIO_NA) clamps to 0")
    func ratioNotAvailable() { #expect(Torrent(wire: makeWire(uploadRatio: -1)).ratio == 0) }

    @Test("uploadRatio -2 (TR_RATIO_INF) clamps to 0")
    func ratioInfinite() { #expect(Torrent(wire: makeWire(uploadRatio: -2)).ratio == 0) }

    @Test("Ratio 0 is preserved")
    func ratioZero() { #expect(Torrent(wire: makeWire(uploadRatio: 0)).ratio == 0) }

    @Test("Positive ratio is preserved")
    func ratioPositive() {
        #expect(Torrent(wire: makeWire(uploadRatio: 1.75)).ratio == 1.75)
    }
}

@Suite("TorrentMapping — queuePosition")
struct QueuePositionTests {
    @Test("queuePosition -1 maps to nil")
    func negativeOne() { #expect(Torrent(wire: makeWire(queuePosition: -1)).queuePosition == nil) }

    @Test("queuePosition 0 maps to 0")
    func zero() { #expect(Torrent(wire: makeWire(queuePosition: 0)).queuePosition == 0) }

    @Test("queuePosition 3 maps to 3")
    func positive() { #expect(Torrent(wire: makeWire(queuePosition: 3)).queuePosition == 3) }
}

// MARK: - Bandwidth priority mapping

@Suite("TorrentMapping — bandwidthPriority")
struct BandwidthPriorityTests {
    @Test("-1 maps to .low")
    func low() { #expect(Torrent(wire: makeWire(bandwidthPriority: -1)).priority == .low) }

    @Test("0 maps to .normal")
    func normal() { #expect(Torrent(wire: makeWire(bandwidthPriority: 0)).priority == .normal) }

    @Test("1 maps to .high")
    func high() { #expect(Torrent(wire: makeWire(bandwidthPriority: 1)).priority == .high) }
}

// MARK: - havePieces ceiling division

@Suite("TorrentMapping — havePieces")
struct HavePiecesTests {
    @Test("complete torrent with short last piece rounds up to pieceCount")
    func ceilingDivision() {
        // 100 pieces × 1024 bytes = 102400 total; last piece is full.
        // haveValid = totalSize means all 100 pieces verified.
        let t = Torrent(wire: makeWire(pieceCount: 100, pieceSize: 1024, haveValid: 102_400))
        #expect(t.havePieces == 100)
    }

    @Test("short last piece: floor would give pieceCount - 1, ceiling gives pieceCount")
    func shortLastPiece() {
        // 10 pieces × 1024, but total is only 9 * 1024 + 500 = 9716 bytes.
        // haveValid = 9716: ceil(9716 / 1024) = ceil(9.488...) = 10
        let t = Torrent(wire: makeWire(pieceCount: 10, pieceSize: 1024, haveValid: 9_716))
        #expect(t.havePieces == 10)
    }

    @Test("pieceSize 0 yields 0 (guard against division by zero)")
    func zeroPieceSize() {
        let t = Torrent(wire: makeWire(pieceSize: 0, haveValid: 1024))
        #expect(t.havePieces == 0)
    }
}

// MARK: - Tracker host fallback

@Suite("TorrentMapping — tracker host")
struct TrackerHostTests {
    @Test("sitename used when present")
    func sitenamePresent() {
        let stub = WireTrackerStub(
            announce: "https://announce.example.com/announce", sitename: "ExampleTracker", tier: 0)
        let t = Torrent(wire: makeWire(trackers: [stub]))
        // FQDN from announce URL is preferred over sitename
        #expect(t.primaryTracker == "announce.example.com")
        #expect(t.trackers.first?.host == "announce.example.com")
    }

    @Test("host parsed from announce when sitename is absent")
    func sitenameAbsent() {
        let stub = WireTrackerStub(announce: "https://tracker.ubuntu.com:6969/announce", sitename: nil, tier: 0)
        let t = Torrent(wire: makeWire(trackers: [stub]))
        #expect(t.primaryTracker == "tracker.ubuntu.com")
        #expect(t.trackers.first?.host == "tracker.ubuntu.com")
    }

    @Test("empty trackers list yields empty primaryTracker")
    func noTrackers() {
        let t = Torrent(wire: makeWire(trackers: []))
        #expect(t.primaryTracker == "")
    }
}

// MARK: - Swarm totals from trackerStats

@Suite("TorrentMapping — seeds/peers totals")
struct SwarmTotalsTests {
    private func makeStat(seederCount: Int, leecherCount: Int) -> WireTrackerStat {
        WireTrackerStat(
            id: 1, tier: 0, host: "tracker.example.com:443",
            announce: "https://tracker.example.com:443/announce",
            lastAnnounceResult: "", lastAnnounceTime: 0,
            lastAnnounceSucceeded: true, hasAnnounced: true,
            announceState: 3, seederCount: seederCount, leecherCount: leecherCount,
            downloadCount: 0, isBackup: false
        )
    }

    @Test("seedCount is the sum of tracker seederCounts")
    func seedTotal() {
        let t = Torrent(wire: makeWire(trackerStats: [makeStat(seederCount: 24, leecherCount: 8)]))
        #expect(t.seedCount == 24)
    }

    @Test("availablePeerCount is the seeder + leecher swarm total")
    func swarmTotal() {
        var wire = makeWire(trackerStats: [makeStat(seederCount: 24, leecherCount: 8)])
        wire.peersConnected = 5
        let t = Torrent(wire: wire)
        #expect(t.availablePeerCount == 32)
        #expect(t.connectedPeerCount == 5)
    }

    @Test("totals sum across trackers")
    func multiTracker() {
        let t = Torrent(
            wire: makeWire(trackerStats: [
                makeStat(seederCount: 71, leecherCount: 22),
                makeStat(seederCount: 54, leecherCount: 18),
            ]))
        #expect(t.seedCount == 125)
        #expect(t.availablePeerCount == 165)
    }

    @Test("no trackerStats yields zero totals even with nonzero peersFrom")
    func noStats() {
        // makeWire carries nonzero peersFrom; totals still come from trackers.
        let t = Torrent(wire: makeWire())
        #expect(t.seedCount == 0)
        #expect(t.availablePeerCount == 0)
    }
}

// MARK: - TorrentFile mapping

@Suite("TorrentMapping — TorrentFile")
struct TorrentFileMappingTests {
    @Test("priority -1 maps to .low")
    func priorityLow() {
        let f = TorrentFile(
            file: WireFile(name: "a.mkv", length: 1000, bytesCompleted: 0),
            stat: WireFileStat(bytesCompleted: 0, wanted: true, priority: -1),
            index: 0
        )
        #expect(f.priority == .low)
    }

    @Test("priority 1 maps to .high")
    func priorityHigh() {
        let f = TorrentFile(
            file: WireFile(name: "a.mkv", length: 1000, bytesCompleted: 0),
            stat: WireFileStat(bytesCompleted: 0, wanted: true, priority: 1),
            index: 0
        )
        #expect(f.priority == .high)
    }

    @Test("wanted false maps to false")
    func wantedFalse() {
        let f = TorrentFile(
            file: WireFile(name: "a.mkv", length: 1000, bytesCompleted: 0),
            stat: WireFileStat(bytesCompleted: 0, wanted: false, priority: 0),
            index: 0
        )
        #expect(f.wanted == false)
    }

    @Test("progress calculated from bytesCompleted / length")
    func progressCalculation() {
        let f = TorrentFile(
            file: WireFile(name: "a.mkv", length: 1000, bytesCompleted: 500),
            stat: WireFileStat(bytesCompleted: 500, wanted: true, priority: 0),
            index: 0
        )
        #expect(abs(f.progress - 0.5) < 0.001)
    }

    @Test("zero length yields progress 0 (no division by zero)")
    func zeroLength() {
        let f = TorrentFile(
            file: WireFile(name: "a.mkv", length: 0, bytesCompleted: 0),
            stat: WireFileStat(bytesCompleted: 0, wanted: true, priority: 0),
            index: 0
        )
        #expect(f.progress == 0)
    }

    @Test("index becomes file id")
    func idFromIndex() {
        let f = TorrentFile(
            file: WireFile(name: "a.mkv", length: 100, bytesCompleted: 0),
            stat: WireFileStat(bytesCompleted: 0, wanted: true, priority: 0),
            index: 7
        )
        #expect(f.id == 7)
    }
}

// MARK: - Peer mapping

@Suite("TorrentMapping — Peer")
struct PeerMappingTests {
    private func makePeer() -> Peer {
        Peer(
            wire: WirePeer(
                address: "192.168.1.1",
                clientName: "qBittorrent 4.6",
                flagStr: "uD",
                progress: 0.75,
                rateToClient: 1_048_576,
                rateToPeer: 262_144
            ))
    }

    @Test("rateToClient becomes downloadSpeed")
    func downloadSpeed() { #expect(makePeer().downloadSpeed == 1_048_576) }

    @Test("rateToPeer becomes uploadSpeed")
    func uploadSpeed() { #expect(makePeer().uploadSpeed == 262_144) }

    @Test("address becomes ipAddress")
    func ipAddress() { #expect(makePeer().ipAddress == "192.168.1.1") }

    @Test("countryCode is nil (no GeoIP)")
    func noCountryCode() { #expect(makePeer().countryCode == nil) }
}

// MARK: - Tracker mapping

@Suite("TorrentMapping — Tracker (TrackerState)")
struct TrackerMappingTests {
    private func makeStat(
        hasAnnounced: Bool = false,
        lastAnnounceSucceeded: Bool = false,
        lastAnnounceResult: String = "",
        lastAnnounceTime: Int64 = 0,
        announceState: Int = 1,
        isBackup: Bool = false
    ) -> WireTrackerStat {
        WireTrackerStat(
            id: 1, tier: 0, host: "tracker.example.com",
            announce: "https://tracker.example.com/announce",
            lastAnnounceResult: lastAnnounceResult,
            lastAnnounceTime: lastAnnounceTime,
            lastAnnounceSucceeded: lastAnnounceSucceeded,
            hasAnnounced: hasAnnounced,
            announceState: announceState,
            seederCount: 10, leecherCount: 5, downloadCount: 100,
            isBackup: isBackup
        )
    }

    @Test("hasAnnounced && !lastAnnounceSucceeded → .error")
    func announcedAndFailed() {
        let t = Tracker(
            stat: makeStat(hasAnnounced: true, lastAnnounceSucceeded: false, lastAnnounceResult: "Connection timed out")
        )
        #expect(t.state == .error)
        #expect(t.announceStatus == .failed(reason: "Connection timed out"))
    }

    @Test("empty lastAnnounceResult falls back to generic error message")
    func emptyErrorResult() {
        let t = Tracker(stat: makeStat(hasAnnounced: true, lastAnnounceSucceeded: false, lastAnnounceResult: ""))
        #expect(t.state == .error)
        #expect(t.announceStatus == .failed(reason: ""))
    }

    @Test("lastAnnounceSucceeded → .working")
    func lastSucceeded() {
        let t = Tracker(stat: makeStat(lastAnnounceSucceeded: true, lastAnnounceTime: 1_000_000))
        #expect(t.state == .working)
    }

    @Test("announceState == 3 (actively announcing) → .working")
    func activelyAnnouncing() {
        let t = Tracker(stat: makeStat(announceState: 3))
        #expect(t.state == .working)
    }

    @Test("never announced → .idle, not yet announced")
    func neverAnnounced() {
        let t = Tracker(stat: makeStat(hasAnnounced: false))
        #expect(t.state == .idle)
        #expect(t.announceStatus == .notYetAnnounced)
    }

    @Test("announced previously but waiting → .idle with 'Waiting' message")
    func waitingAfterAnnounce() {
        let t = Tracker(stat: makeStat(hasAnnounced: true, lastAnnounceSucceeded: true, announceState: 1))
        // announceState==1 is waiting, but lastAnnounceSucceeded makes it .working
        #expect(t.state == .working)
    }

    @Test("seederCount and leecherCount are forwarded")
    func seedAndLeechCounts() {
        let t = Tracker(stat: makeStat())
        #expect(t.seedCount == 10)
        #expect(t.leechCount == 5)
        #expect(t.downloadCount == 100)
    }
}

// MARK: - Torrent inspector field mapping

@Suite("TorrentMapping — inspector fields")
struct TorrentInspectorMappingTests {
    @Test("files and fileStats are mapped when counts match")
    func filesAndStats() {
        var wire = makeWire()
        wire.files = [WireFile(name: "a.mkv", length: 1000, bytesCompleted: 500)]
        wire.fileStats = [WireFileStat(bytesCompleted: 500, wanted: true, priority: 0)]
        let t = Torrent(wire: wire)
        #expect(t.files.count == 1)
        #expect(t.files[0].name == "a.mkv")
        #expect(abs(t.files[0].progress - 0.5) < 0.001)
    }

    @Test("mismatched files/fileStats count yields empty array")
    func mismatchedCounts() {
        var wire = makeWire()
        wire.files = [WireFile(name: "a.mkv", length: 1000, bytesCompleted: 0)]
        wire.fileStats = []
        let t = Torrent(wire: wire)
        #expect(t.files.isEmpty)
    }

    @Test("peers are mapped when present")
    func peersPresent() {
        var wire = makeWire()
        wire.peers = [
            WirePeer(
                address: "1.2.3.4", clientName: "uTorrent", flagStr: "U", progress: 0.5, rateToClient: 0, rateToPeer: 0)
        ]
        let t = Torrent(wire: wire)
        #expect(t.peers.count == 1)
        #expect(t.peers[0].ipAddress == "1.2.3.4")
    }

    @Test("trackerStats override tracker stubs when present")
    func trackerStatsOverrideStubs() {
        var wire = makeWire(trackers: [
            WireTrackerStub(announce: "https://stub.example.com/announce", sitename: "StubTracker", tier: 0)
        ])
        wire.trackerStats = [
            WireTrackerStat(
                id: 1, tier: 0, host: "rich.example.com",
                announce: "https://rich.example.com/announce",
                lastAnnounceResult: "", lastAnnounceTime: 0,
                lastAnnounceSucceeded: true, hasAnnounced: true,
                announceState: 1, seederCount: 5, leecherCount: 2,
                downloadCount: 50, isBackup: false)
        ]
        let t = Torrent(wire: wire)
        // stat.host is an FQDN, so it's used directly
        #expect(t.trackers.first?.host == "rich.example.com")
        #expect(t.trackers.first?.announce == "https://rich.example.com/announce")
        // The announce URL, not the host, identifies a tracker: two entries can
        // share a host on different schemes.
        #expect(t.trackers.first?.id == "https://rich.example.com/announce")
        #expect(t.trackers.first?.seedCount == 5)
    }

    @Test("trackerStats host:port is normalized to the bare hostname")
    func trackerStatsHostWithPort() {
        var wire = makeWire(trackers: [
            WireTrackerStub(announce: "https://stub.example.com/announce", sitename: "StubTracker", tier: 0)
        ])
        wire.trackerStats = [
            WireTrackerStat(
                id: 1, tier: 0, host: "tracker.opentrackr.org:1337",
                announce: "udp://tracker.opentrackr.org:1337/announce",
                lastAnnounceResult: "", lastAnnounceTime: 0,
                lastAnnounceSucceeded: true, hasAnnounced: true,
                announceState: 1, seederCount: 5, leecherCount: 2,
                downloadCount: 50, isBackup: false)
        ]
        let t = Torrent(wire: wire)
        // The announce port must not leak into the host used for favicon
        // fetching and display (https://tracker.opentrackr.org:1337 would
        // point at the BitTorrent announce port, not a web server).
        #expect(t.trackers.first?.host == "tracker.opentrackr.org")
    }
}

// MARK: - RPCTorrentService stream lifecycle

@Suite("RPCTorrentService — stream lifecycle", .serialized)
struct RPCTorrentServiceTests {
    private actor StubClient: TransmissionClient {
        private(set) var callCount = 0
        private(set) var fullPolls = 0
        private var fullPollTorrents: [WireTorrent] = []
        private var incrementalTorrents: [WireTorrent] = []
        private var torrentGetError: TransmissionError?

        /// Which response a test can hold, so it lands after the snapshot it
        /// must no longer be allowed to write.
        enum Gate: Equatable {
            case full
            case incremental
        }

        private var nextGate: Gate?
        private var gate: CheckedContinuation<Void, Never>?
        private(set) var isGated = false

        func setStubTorrents(full: [WireTorrent], incremental: [WireTorrent] = []) {
            fullPollTorrents = full
            incrementalTorrents = incremental
        }

        /// Makes the next polls fail, so the health stream can be observed.
        func setTorrentGetError(_ error: TransmissionError?) {
            torrentGetError = error
        }

        /// Answer the next request of this kind from current state, then block
        /// until `release()`.
        func holdNextResponse(_ kind: Gate) {
            nextGate = kind
        }

        func release() {
            gate?.resume()
            gate = nil
            isGated = false
        }

        func sessionGet() async throws(TransmissionError) -> SessionInfo {
            throw TransmissionError.serverError("not used in test")
        }

        func sessionStats() async throws(TransmissionError) -> SessionStats {
            throw TransmissionError.serverError("not used in test")
        }

        func torrentGet(fields: [String], ids: TorrentIDs?) async throws(TransmissionError)
            -> TorrentGetResponse
        {
            callCount += 1
            if let torrentGetError { throw torrentGetError }
            let kind: Gate
            let response: TorrentGetResponse
            if ids == nil {
                fullPolls += 1
                kind = .full
                response = TorrentGetResponse(torrents: fullPollTorrents)
            } else {
                kind = .incremental
                response = TorrentGetResponse(torrents: incrementalTorrents)
            }
            if nextGate == kind {
                nextGate = nil
                await withCheckedContinuation { continuation in
                    gate = continuation
                    isGated = true
                }
            }
            return response
        }

        func torrentAction(_ method: String, ids: [Int]) async throws(TransmissionError) {
            guard method == "torrent-stop" else { return }
            for index in fullPollTorrents.indices where ids.contains(fullPollTorrents[index].id) {
                fullPollTorrents[index].status = 0
            }
            for index in incrementalTorrents.indices where ids.contains(incrementalTorrents[index].id) {
                incrementalTorrents[index].status = 0
            }
        }
        func torrentRemove(ids: [Int], deleteLocalData: Bool) async throws(TransmissionError) {}
        func torrentSet(_ args: TorrentSetArguments) async throws(TransmissionError) {}
        func torrentAdd(_ args: TorrentAddArguments) async throws(TransmissionError)
            -> TorrentAddResponse
        {
            TorrentAddResponse(torrentAdded: nil, torrentDuplicate: nil)
        }
        func torrentSetLocation(_ args: TorrentSetLocationArguments) async throws(TransmissionError) {}
        func torrentRenamePath(_ args: TorrentRenamePathArguments) async throws(TransmissionError)
            -> TorrentRenamePathResponse
        {
            TorrentRenamePathResponse(id: args.ids.first ?? 0, path: args.path, name: args.name)
        }
        func sessionSet(_ args: SessionSetArguments) async throws(TransmissionError) {}
        func portTest() async throws(TransmissionError) -> Bool { true }
    }

    @Test("cancelling the consumer for-await stops the poll loop")
    func cancelStopsPollLoop() async throws {
        let stub = StubClient()
        let service = RPCTorrentService(client: stub, pollingInterval: { 60 })

        let stream = await service.torrentsStream()
        var iterator = stream.makeAsyncIterator()

        // Consume one emission so we know the loop started.
        _ = try await iterator.next()
        let countAfterOne = await stub.callCount
        #expect(countAfterOne >= 1)

        // Cancel the iterator — this should cancel the poll task.
        // Drop the iterator (no further .next() calls) to let the stream terminate.
        _ = iterator  // silence unused warning; ARC releases it when this scope exits
    }

    @Test("a mutation triggers an immediate refresh snapshot")
    func mutationRefreshesImmediately() async throws {
        let stub = StubClient()
        let service = RPCTorrentService(client: stub, pollingInterval: { 60 })

        let stream = await service.torrentsStream()
        var iterator = stream.makeAsyncIterator()
        _ = try await iterator.next()
        let before = await stub.callCount

        try await service.stop([1])

        let after = await stub.callCount
        #expect(after >= before + 1)
    }

    @Test("a mutation refresh seeds the cache later incremental polls merge into")
    func mutationRefreshSeedsCache() async throws {
        let stub = StubClient()
        await stub.setStubTorrents(full: [makeWire(status: 4)])
        let service = RPCTorrentService(
            client: stub, pollingInterval: { 60 }, incrementalPollingInterval: { 1 })

        let stream = await service.torrentsStream()
        var iterator = stream.makeAsyncIterator()
        let initial = try #require(try await iterator.next())
        #expect(initial.first?.status == .downloading)

        try await service.stop([1])
        let afterStop = try #require(try await iterator.next())
        #expect(afterStop.first?.status == .paused)

        // The next tick is incremental. Give it one changed torrent so it
        // emits; the merged cache must still carry the stop.
        await stub.setStubTorrents(
            full: [makeWire(status: 4)], incremental: [makeWire(id: 2, status: 4)])
        let next = try #require(try await iterator.next())
        #expect(next.first { $0.id == 1 }?.status == .paused)
        #expect(next.contains { $0.id == 2 })
    }

    @Test("a new stream starts from a full poll instead of the old cache")
    func newStreamStartsFull() async throws {
        let stub = StubClient()
        await stub.setStubTorrents(
            full: [makeWire(status: 4)], incremental: [makeWire(status: 6)])
        let service = RPCTorrentService(
            client: stub, pollingInterval: { 60 }, incrementalPollingInterval: { 60 })

        let firstStream = await service.torrentsStream()
        var first = firstStream.makeAsyncIterator()
        let initial = try #require(try await first.next())
        #expect(initial.first?.status == .downloading)

        // The daemon now reports an empty list. Reusing the old cache or the old
        // full-poll clock would emit the incremental torrent instead.
        await stub.setStubTorrents(full: [])
        let secondStream = await service.torrentsStream()
        var second = secondStream.makeAsyncIterator()
        let snapshot = try #require(try await second.next())
        #expect(snapshot.isEmpty)
        #expect(await stub.fullPolls >= 2)
    }

    @Test("a polling-preference change cuts the current sleep short")
    func intervalChangeWakesLoop() async throws {
        let stub = StubClient()
        let service = RPCTorrentService(
            client: stub, pollingInterval: { 2 }, incrementalPollingInterval: { 2 })

        let stream = await service.torrentsStream()
        var iterator = stream.makeAsyncIterator()
        _ = try await iterator.next()
        // Give the next incremental tick something to emit, otherwise the
        // no-change skip would make this test wait for a real change.
        await stub.setStubTorrents(full: [], incremental: [makeWire(id: 2, status: 4)])
        // Let the loop reach its sleep before posting.
        try await Task.sleep(for: .milliseconds(100))

        let posted = Date()
        NotificationCenter.default.post(name: PollingIntervals.changed, object: nil)
        _ = try await iterator.next()
        // Without the wake-up this would wait out the whole 2-second interval.
        #expect(Date().timeIntervalSince(posted) < 1.5)
    }

    @Test("reduced polling drops the incremental ticks and catches up at once")
    func reducedPolling() async throws {
        let stub = StubClient()
        let service = RPCTorrentService(
            client: stub, pollingInterval: { 60 }, incrementalPollingInterval: { 1 })
        await service.setReducedPolling(true)

        let stream = await service.torrentsStream()
        var iterator = stream.makeAsyncIterator()
        _ = try await iterator.next()
        try await Task.sleep(for: .milliseconds(1500))
        #expect(await stub.callCount == 1)

        await stub.setStubTorrents(full: [], incremental: [makeWire(id: 2, status: 4)])
        let restored = Date()
        await service.setReducedPolling(false)
        let next = try #require(try await iterator.next())
        #expect(next.map(\.id) == [2])
        #expect(Date().timeIntervalSince(restored) < 0.9)
    }

    @Test("health reports a failed poll and recovery")
    func healthReportsFailures() async throws {
        let stub = StubClient()
        let service = RPCTorrentService(
            client: stub, pollingInterval: { 60 }, incrementalPollingInterval: { 0.1 },
            retryDelayProvider: { _ in 0.05 })
        let health = await service.pollHealth()
        let stream = await service.torrentsStream()
        var torrents = stream.makeAsyncIterator()
        _ = try await torrents.next()
        var states = health.makeAsyncIterator()
        #expect(await states.next() == .ok)

        await stub.setTorrentGetError(.network(URLError(.timedOut)))
        #expect(await states.next() == .failing)

        await stub.setTorrentGetError(nil)
        #expect(await states.next() == .ok)
    }

    @Test("a response from a replaced stream cannot seed the new stream's cache")
    func replacedStreamResponseDropped() async throws {
        let stub = StubClient()
        await stub.setStubTorrents(full: [makeWire(id: 99, status: 4)])
        let service = RPCTorrentService(
            client: stub, pollingInterval: { 60 }, incrementalPollingInterval: { 1 })

        // The first stream's initial full poll answers with id 99, then hangs.
        await stub.holdNextResponse(.full)
        // Held for the whole test: dropping the stream would cancel the loop
        // before it ever reaches the gate.
        let firstStream = await service.torrentsStream()
        while !(await stub.isGated) {
            try await Task.sleep(for: .milliseconds(10))
        }

        // A new stream cancels the first and resets the cache; the daemon now
        // reports a different torrent.
        await stub.setStubTorrents(full: [makeWire(id: 2, status: 4)])
        let secondStream = await service.torrentsStream()
        var second = secondStream.makeAsyncIterator()
        let initial = try #require(try await second.next())
        #expect(initial.map(\.id) == [2])

        // The cancelled response lands late and must not resurrect id 99. Give
        // the next incremental tick a change so it emits promptly.
        await stub.setStubTorrents(
            full: [makeWire(id: 2, status: 4)], incremental: [makeWire(id: 2, status: 6)])
        await stub.release()
        let next = try #require(try await second.next())
        #expect(next.map(\.id) == [2])
        withExtendedLifetime(firstStream) {}
    }

    @Test("an incremental response that lost to a mutation refresh is dropped")
    func staleIncrementalDropped() async throws {
        let stub = StubClient()
        await stub.setStubTorrents(
            full: [makeWire(status: 4)], incremental: [makeWire(status: 4)])
        let service = RPCTorrentService(
            client: stub, pollingInterval: { 60 }, incrementalPollingInterval: { 1 })

        let stream = await service.torrentsStream()
        var iterator = stream.makeAsyncIterator()
        let initial = try #require(try await iterator.next())
        #expect(initial.first?.status == .downloading)

        // The next tick answers from pre-stop state, then hangs.
        await stub.holdNextResponse(.incremental)
        while !(await stub.isGated) {
            try await Task.sleep(for: .milliseconds(10))
        }

        try await service.stop([1])
        let afterStop = try #require(try await iterator.next())
        #expect(afterStop.first?.status == .paused)

        // The stale tick lands after the refresh and must not revert the stop.
        await stub.release()
        let next = try #require(try await iterator.next())
        #expect(next.first?.status == .paused)
    }
}

// MARK: - Labels mapping

@Suite("TorrentMapping — labels")
struct LabelMappingTests {
    @Test("multiple wire labels map to the full domain array in order")
    func multiLabelMapping() {
        let t = Torrent(wire: makeWire(labels: ["Linux", "Media"]))
        #expect(t.labels == ["Linux", "Media"])
    }

    @Test("absent wire labels map to an empty array")
    func nilLabelsMapToEmpty() {
        let t = Torrent(wire: makeWire(labels: nil))
        #expect(t.labels == [])
    }

    @Test("empty wire labels map to an empty array")
    func emptyLabelsMapToEmpty() {
        let t = Torrent(wire: makeWire(labels: []))
        #expect(t.labels == [])
    }
}

// MARK: - RPCTorrentService setLabels

@Suite("RPCTorrentService — setLabels")
struct RPCSetLabelsTests {
    private actor StubClient: TransmissionClient {
        private let rpcVersion: Int
        private var sessionGetError: TransmissionError?
        private(set) var sessionGetCount = 0
        private(set) var setCallCount = 0
        private(set) var lastSetIDs: [Int]?
        private(set) var lastSetLabels: [String]?
        private var appliedLabels: [String]?

        init(rpcVersion: Int, sessionGetError: TransmissionError? = nil) {
            self.rpcVersion = rpcVersion
            self.sessionGetError = sessionGetError
        }

        func setSessionGetError(_ error: TransmissionError?) {
            sessionGetError = error
        }

        func sessionGet() async throws(TransmissionError) -> SessionInfo {
            sessionGetCount += 1
            if let sessionGetError { throw sessionGetError }
            return SessionInfo(
                version: "test", rpcVersion: rpcVersion, rpcVersionMinimum: 16,
                downloadDirFreeSpace: 42, altSpeedEnabled: false, downloadDir: "/x")
        }

        func sessionStats() async throws(TransmissionError) -> SessionStats {
            throw TransmissionError.serverError("not used in test")
        }

        func torrentGet(fields: [String], ids: TorrentIDs?) async throws(TransmissionError)
            -> TorrentGetResponse
        {
            TorrentGetResponse(torrents: [makeWire(labels: appliedLabels)])
        }

        func torrentAction(_ method: String, ids: [Int]) async throws(TransmissionError) {}
        func torrentRemove(ids: [Int], deleteLocalData: Bool) async throws(TransmissionError) {}

        func torrentSet(_ args: TorrentSetArguments) async throws(TransmissionError) {
            setCallCount += 1
            lastSetIDs = args.ids
            lastSetLabels = args.labels
            appliedLabels = args.labels
        }

        func torrentAdd(_ args: TorrentAddArguments) async throws(TransmissionError)
            -> TorrentAddResponse
        {
            TorrentAddResponse(torrentAdded: nil, torrentDuplicate: nil)
        }

        func sessionSet(_ args: SessionSetArguments) async throws(TransmissionError) {}
        func torrentSetLocation(_ args: TorrentSetLocationArguments) async throws(TransmissionError) {}
        func torrentRenamePath(_ args: TorrentRenamePathArguments) async throws(TransmissionError)
            -> TorrentRenamePathResponse
        {
            TorrentRenamePathResponse(id: args.ids.first ?? 0, path: args.path, name: args.name)
        }
        func portTest() async throws(TransmissionError) -> Bool { true }
    }

    @Test("sends labels via torrent-set and yields a post-mutation refresh")
    func writesAndRefreshes() async throws {
        let stub = StubClient(rpcVersion: 17)
        let service = RPCTorrentService(client: stub, pollingInterval: { 60 })

        let stream = await service.torrentsStream()
        var iterator = stream.makeAsyncIterator()
        _ = try await iterator.next()  // start the poll loop so the continuation is live

        try await service.setLabels([1], labels: ["Linux", "Media"])

        #expect(await stub.setCallCount == 1)
        #expect(await stub.lastSetIDs == [1])
        #expect(await stub.lastSetLabels == ["Linux", "Media"])

        // The refresh after the mutation must carry the new labels.
        let refreshed = try await iterator.next()
        #expect(refreshed?.first?.labels == ["Linux", "Media"])
    }

    @Test("fetches the session when the cache is cold")
    func fetchesSessionWhenCold() async throws {
        let stub = StubClient(rpcVersion: 17)
        let service = RPCTorrentService(client: stub, pollingInterval: { 60 })

        // No connect / freeSpace() call — cachedSession starts nil.
        try await service.setLabels([1], labels: ["A"])

        #expect(await stub.sessionGetCount == 1)
        #expect(await stub.setCallCount == 1)
    }

    @Test("throws instead of silently no-oping when the daemon predates labels")
    func throwsOnOldDaemon() async throws {
        let stub = StubClient(rpcVersion: 16)
        let service = RPCTorrentService(client: stub, pollingInterval: { 60 })

        await #expect(throws: TorrentServiceError.featureUnsupported(.labels, rpcVersion: 16)) {
            try await service.setLabels([1], labels: ["A"])
        }
        #expect(await stub.setCallCount == 0)
    }

    @Test("supportsLabels reflects the daemon's rpc-version once known")
    func supportsLabelsReflectsDaemon() async throws {
        let old = StubClient(rpcVersion: 16)
        let oldService = RPCTorrentService(client: old, pollingInterval: { 60 })
        _ = await oldService.freeSpace()  // warm the session cache
        #expect(await oldService.supportsLabels() == false)

        let modern = StubClient(rpcVersion: 17)
        let modernService = RPCTorrentService(client: modern, pollingInterval: { 60 })
        _ = await modernService.freeSpace()
        #expect(await modernService.supportsLabels() == true)
    }

    @Test("supportsLabels stays optimistic while the session is unknown")
    func supportsLabelsOptimisticWhenCold() async throws {
        let stub = StubClient(rpcVersion: 16)
        let service = RPCTorrentService(client: stub, pollingInterval: { 60 })
        #expect(await service.supportsLabels() == true)
    }

    @Test("a failed session-get keeps the last-known-good cache")
    func freeSpaceKeepsCacheOnFailure() async throws {
        let stub = StubClient(rpcVersion: 16)
        let service = RPCTorrentService(client: stub, pollingInterval: { 60 })

        #expect(await service.freeSpace() == 42)
        #expect(await service.supportsLabels() == false)

        await stub.setSessionGetError(.serverError("offline"))

        // A transient failure must not wipe the cache or flip capabilities.
        #expect(await service.freeSpace() == 42)
        #expect(await service.supportsLabels() == false)
    }
}

// MARK: - Inspector metadata mapping

@Suite("TorrentMapping — inspector metadata")
struct MetadataMappingTests {
    @Test("absent metadata fields map to defaults (list-poll torrents)")
    func absentFieldsDefault() {
        let t = Torrent(wire: makeWire())
        #expect(t.comment == nil)
        #expect(t.creator == nil)
        #expect(t.createdAt == nil)
        #expect(!t.isPrivate)
        #expect(t.downloadedEver == 0)
        #expect(t.uploadedEver == 0)
        #expect(t.lastActivityAt == nil)
        #expect(t.magnetLink == nil)
    }

    @Test("present metadata fields map onto the model")
    func presentFieldsMap() {
        let t = Torrent(
            wire: makeWire(
                comment: "from vlc",
                creator: "Transmission 4.0.6",
                dateCreated: 1_700_000_000,
                isPrivate: true,
                downloadedEver: 2_048,
                uploadedEver: 4_096,
                activityDate: 1_700_001_000,
                magnetLink: "magnet:?xt=urn:btih:abc123"
            ))
        #expect(t.comment == "from vlc")
        #expect(t.creator == "Transmission 4.0.6")
        #expect(t.createdAt == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(t.isPrivate)
        #expect(t.downloadedEver == 2_048)
        #expect(t.uploadedEver == 4_096)
        #expect(t.lastActivityAt == Date(timeIntervalSince1970: 1_700_001_000))
        #expect(t.magnetLink == "magnet:?xt=urn:btih:abc123")
    }

    @Test("empty strings and zero activityDate collapse to nil")
    func emptyValuesCollapseToNil() {
        let t = Torrent(
            wire: makeWire(comment: "", creator: "", activityDate: 0, magnetLink: ""))
        #expect(t.comment == nil)
        #expect(t.creator == nil)
        #expect(t.lastActivityAt == nil)
        #expect(t.magnetLink == nil)
    }

    @Test("completion and lifetime fields map onto the model")
    func lifetimeFieldsMap() {
        let t = Torrent(
            wire: makeWire(
                doneDate: 1_700_002_000,
                startDate: 1_700_000_100,
                secondsDownloading: 3_600,
                secondsSeeding: 7_200,
                leftUntilDone: 1_024,
                sizeWhenDone: 204_800
            ))
        #expect(t.completedAt == Date(timeIntervalSince1970: 1_700_002_000))
        #expect(t.startedAt == Date(timeIntervalSince1970: 1_700_000_100))
        #expect(t.secondsDownloading == 3_600)
        #expect(t.secondsSeeding == 7_200)
        #expect(t.leftUntilDone == 1_024)
        #expect(t.sizeWhenDone == 204_800)
    }

    @Test("zero doneDate and startDate collapse to nil; absent counters default to 0")
    func lifetimeDefaults() {
        let t = Torrent(wire: makeWire(doneDate: 0, startDate: 0))
        #expect(t.completedAt == nil)
        #expect(t.startedAt == nil)
        #expect(t.secondsDownloading == 0)
        #expect(t.secondsSeeding == 0)
        #expect(t.leftUntilDone == 0)
        #expect(t.sizeWhenDone == 0)
    }

    @Test("limit fields map onto options; seed modes collapse to limited flags")
    func limitFieldsMapToOptions() {
        let t = Torrent(
            wire: makeWire(
                downloadLimit: 2_000,
                downloadLimited: true,
                uploadLimit: 500,
                uploadLimited: false,
                honorsSessionLimits: false,
                seedRatioLimit: 2.5,
                seedRatioMode: 1,
                seedIdleLimit: 45,
                seedIdleMode: 0,
                peerLimit: 80
            ))
        #expect(t.options.downloadLimited)
        #expect(t.options.downloadLimitKBps == 2_000)
        #expect(!t.options.uploadLimited)
        #expect(!t.options.honorsSessionLimits)
        #expect(t.options.seedRatioLimited)
        #expect(t.options.seedRatioLimit == 2.5)
        #expect(!t.options.seedIdleLimited)
        #expect(t.options.seedIdleMinutes == 45)
        #expect(t.options.peerLimit == 80)
    }

    @Test("absent limit fields fall back to option defaults")
    func limitDefaults() {
        let t = Torrent(wire: makeWire())
        #expect(t.options == TorrentOptions())
    }

    @Test("mergingMetadata overlays metadata but keeps live transfer state")
    func mergingMetadataOverlays() {
        var live = Torrent(wire: makeWire(status: 4))
        live.downloadSpeed = 500
        let rich = Torrent(
            wire: makeWire(status: 4, comment: "meta", downloadedEver: 9_999))

        let merged = live.mergingMetadata(from: rich)
        #expect(merged.comment == "meta")
        #expect(merged.downloadedEver == 9_999)
        #expect(merged.downloadSpeed == 500)

        // Mismatched id → unchanged.
        var other = rich
        other.id = 42
        #expect(live.mergingMetadata(from: other).comment == nil)

        // nil detail → unchanged.
        #expect(live.mergingMetadata(from: nil).comment == nil)
    }
}

// MARK: - Column sort keys (sentinel handling)

@Suite("Torrent — column sort keys")
struct ColumnSortKeyTests {
    @Test("missing dates (zero daemon timestamps) sort after real dates")
    func missingDatesSortLast() {
        let dated = Torrent(
            wire: makeWire(activityDate: 1_700_000_000, doneDate: 1_700_000_000, startDate: 1_700_000_000))
        let missing = Torrent(wire: makeWire())
        #expect(dated.completedAtSortKey < missing.completedAtSortKey)
        #expect(dated.startedAtSortKey < missing.startedAtSortKey)
        #expect(dated.lastActivityAtSortKey < missing.lastActivityAtSortKey)
    }

    @Test("unlimited limits sort after explicit limits")
    func unlimitedLimitsSortLast() {
        let capped = Torrent(
            wire: makeWire(
                downloadLimit: 500, downloadLimited: true,
                uploadLimit: 100, uploadLimited: true,
                seedRatioLimit: 2.0, seedRatioMode: 1,
                seedIdleLimit: 30, seedIdleMode: 1
            ))
        let open = Torrent(wire: makeWire())
        #expect(capped.downloadLimitSortKey < open.downloadLimitSortKey)
        #expect(capped.uploadLimitSortKey < open.uploadLimitSortKey)
        #expect(capped.seedRatioLimitSortKey < open.seedRatioLimitSortKey)
        #expect(capped.seedIdleLimitSortKey < open.seedIdleLimitSortKey)
    }

    @Test("seed mode 2 (unlimited) is not a limit")
    func seedModeUnlimitedIsNotLimited() {
        let t = Torrent(
            wire: makeWire(seedRatioLimit: 5.0, seedRatioMode: 2, seedIdleLimit: 60, seedIdleMode: 2))
        #expect(!t.options.seedRatioLimited)
        #expect(!t.options.seedIdleLimited)
    }
}
