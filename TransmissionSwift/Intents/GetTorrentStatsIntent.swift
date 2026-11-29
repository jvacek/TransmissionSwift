// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Structured statistics for one torrent, so Shortcuts can chain individual
/// fields (progress, speeds, ratio) instead of parsing a string.
struct TorrentStatsEntity: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("torrentStatsEntity.typeName", defaultValue: "Torrent Stats", table: "Intents"))

    @Property(
        title: LocalizedStringResource("torrentStatsEntity.name.property", defaultValue: "Name", table: "Intents"))
    var name: String
    @Property(
        title: LocalizedStringResource("torrentStatsEntity.status.property", defaultValue: "Status", table: "Intents"))
    var status: String
    @Property(
        title: LocalizedStringResource(
            "torrentStatsEntity.progress.property", defaultValue: "Progress (%)", table: "Intents"))
    var progressPercent: Int
    @Property(
        title: LocalizedStringResource(
            "torrentStatsEntity.downloadSpeed.property", defaultValue: "Download Speed (bytes/s)", table: "Intents"))
    var downloadSpeed: Int
    @Property(
        title: LocalizedStringResource(
            "torrentStatsEntity.uploadSpeed.property", defaultValue: "Upload Speed (bytes/s)", table: "Intents"))
    var uploadSpeed: Int
    @Property(
        title: LocalizedStringResource("torrentStatsEntity.peers.property", defaultValue: "Peers", table: "Intents"))
    var connectedPeerCount: Int
    @Property(
        title: LocalizedStringResource("torrentStatsEntity.ratio.property", defaultValue: "Ratio", table: "Intents"))
    var ratio: Double

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(stringLiteral: summary))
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
            String(localized: .Intents.torrentStatsEntitySummaryDownloadSpeed(speed: down)),
            String(localized: .Intents.torrentStatsEntitySummaryUploadSpeed(speed: up)),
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
    static let title: LocalizedStringResource = LocalizedStringResource(
        "getTorrentStats.title", defaultValue: "Get Torrent Stats", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "getTorrentStats.description",
                defaultValue: "Reports progress and transfer speeds for a single torrent on a Transmission server.",
                table: "Intents"))
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource("getTorrentStats.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("getTorrentStats.torrent.parameter", defaultValue: "Torrent", table: "Intents"))
    var torrent: TorrentEntity

    func perform() async throws -> some IntentResult & ReturnsValue<TorrentStatsEntity> & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, service) = try environment.requireService(server)
        let targets = try await TorrentCatalog.targets([torrent], profile: profile, service: service)
        guard let target = targets.first else {
            throw IntentError(
                message: String(localized: .Intents.getTorrentStatsErrorTorrentNotFound(server: profile.label)))
        }
        let stats = TorrentStatsEntity(torrent: target)
        return .result(value: stats, dialog: IntentDialog(stringLiteral: stats.summary))
    }
}
