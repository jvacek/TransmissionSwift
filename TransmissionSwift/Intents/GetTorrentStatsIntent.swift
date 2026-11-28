// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Structured statistics for one torrent, so Shortcuts can chain individual
/// fields (progress, speeds, ratio) instead of parsing a string.
struct TorrentStatsEntity: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Torrent Stats")

    @Property(title: "Name") var name: String
    @Property(title: "Status") var status: String
    @Property(title: "Progress (%)") var progressPercent: Int
    @Property(title: "Download Speed (bytes/s)") var downloadSpeed: Int
    @Property(title: "Upload Speed (bytes/s)") var uploadSpeed: Int
    @Property(title: "Peers") var connectedPeerCount: Int
    @Property(title: "Ratio") var ratio: Double

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(summary)")
    }

    /// Human-readable one-liner for `displayRepresentation` and tests. Not a
    /// `@Property`, so it doesn't duplicate the fields in the variable picker.
    var summary: String {
        let progress = (Double(progressPercent) / 100).formatted(.percent)
        let down = ColumnFormatters.humanizedSpeed(Int64(downloadSpeed))
        let up = ColumnFormatters.humanizedSpeed(Int64(uploadSpeed))
        let parts = [
            status,
            progress,
            String(localized: "down \(down)"),
            String(localized: "up \(up)"),
        ]
        return "\(name): \(parts.joined(separator: " · "))"
    }

    init() {
        name = ""
        status = ""
        progressPercent = 0
        downloadSpeed = 0
        uploadSpeed = 0
        connectedPeerCount = 0
        ratio = 0
    }

    init(torrent: Torrent) {
        self.init()
        name = torrent.name
        status = torrent.status.displayLabel
        progressPercent = Int((torrent.progress * 100).rounded())
        downloadSpeed = Int(torrent.downloadSpeed)
        uploadSpeed = Int(torrent.uploadSpeed)
        connectedPeerCount = torrent.connectedPeerCount
        ratio = torrent.ratio
    }
}

/// Reports progress and speeds for one torrent. Server-wide counts and speeds
/// are `GetServerStatsIntent`; this action is always scoped to a torrent.
struct GetTorrentStatsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Torrent Stats"
    static var description: IntentDescription? {
        IntentDescription(
            "Reports progress and transfer speeds for a single torrent on a Transmission server.")
    }
    static let openAppWhenRun = false

    @Parameter(title: "Server")
    var server: ServerEntity?

    @Parameter(title: "Torrent")
    var torrent: TorrentEntity

    func perform() async throws -> some IntentResult & ReturnsValue<TorrentStatsEntity> & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, service) = try environment.requireService(server)
        let targets = try await TorrentCatalog.targets([torrent], profile: profile, service: service)
        guard let target = targets.first else {
            throw IntentError(message: String(localized: "That torrent isn't on \(profile.label)."))
        }
        let stats = TorrentStatsEntity(torrent: target)
        return .result(value: stats, dialog: "\(stats.summary)")
    }
}
