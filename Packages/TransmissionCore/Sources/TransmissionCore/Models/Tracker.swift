// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// One tracker announce endpoint for a torrent.
public struct Tracker: Identifiable, Hashable, Sendable {
    /// The announce URL identifies a tracker on the daemon, so it keys the view;
    /// two entries can share a host (http and https, say).
    public var id: String { announce.isEmpty ? "\(tier)-\(host)" : announce }
    /// Failover tier. Lower numbers are tried first; same-tier trackers race.
    public var tier: Int
    public var host: String
    /// Full announce URL. Empty only for fixtures built without one.
    public var announce: String
    public var announceStatus: TrackerAnnounceStatus
    public var seedCount: Int
    public var leechCount: Int
    public var downloadCount: Int

    public init(
        tier: Int,
        host: String,
        announce: String = "",
        announceStatus: TrackerAnnounceStatus,
        seedCount: Int,
        leechCount: Int,
        downloadCount: Int
    ) {
        self.tier = tier
        self.host = host
        self.announce = announce
        self.announceStatus = announceStatus
        self.seedCount = seedCount
        self.leechCount = leechCount
        self.downloadCount = downloadCount
    }
}

extension Tracker {
    public var state: TrackerState {
        switch announceStatus {
        case .failed: .error
        case .working: .working
        case .waiting, .notYetAnnounced, .unknown: .idle
        }
    }
}

/// Where a tracker stands with announcing. Typed rather than a sentence so
/// the app writes the copy and relative times stay live.
public enum TrackerAnnounceStatus: Hashable, Sendable {
    /// The last announce failed. `reason` is the daemon's message, empty when
    /// it gave none.
    case failed(reason: String)
    /// Announcing works. `lastAnnounce` is nil before the daemon reports one.
    case working(lastAnnounce: Date?)
    /// Announced before; the next announce is pending.
    case waiting
    case notYetAnnounced
    /// Only the lightweight tracker list was fetched, without stats.
    case unknown
}

public enum TrackerState: String, Sendable, Hashable, CaseIterable, Codable {
    case working, idle, error
}
