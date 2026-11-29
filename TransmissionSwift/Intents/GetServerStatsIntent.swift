// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import Foundation
import TransmissionCore
import TransmissionRPC

/// Server-wide stats as a structured result, so a shortcut can chain individual
/// fields (counts, speeds, free space) instead of parsing the dialog string.
/// Free space lives here rather than in its own action: it is a server fact, and
/// a single "server stats" result is easier to chain than two.
struct ServerStatsEntity: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("serverInfoEntity.typeName", defaultValue: "Server Info", table: "Intents"))

    @Property(
        title: LocalizedStringResource("serverInfoEntity.server.property", defaultValue: "Server", table: "Intents"))
    var server: String
    /// The profile UUID, so the result is self-describing and a shortcut can
    /// build a `transmissionswift://<serverID>/<torrentID>` link.
    @Property(
        title: LocalizedStringResource(
            "serverInfoEntity.serverID.property", defaultValue: "Server ID", table: "Intents")) var serverID: String
    @Property(
        title: LocalizedStringResource(
            "serverInfoEntity.torrentCount.property", defaultValue: "Torrent Count", table: "Intents"))
    var torrentCount: Int
    @Property(
        title: LocalizedStringResource(
            "serverInfoEntity.activeCount.property", defaultValue: "Active Count", table: "Intents")) var activeCount:
        Int
    @Property(
        title: LocalizedStringResource(
            "serverInfoEntity.pausedCount.property", defaultValue: "Paused Count", table: "Intents")) var pausedCount:
        Int
    @Property(
        title: LocalizedStringResource(
            "serverInfoEntity.downloadSpeed.property", defaultValue: "Download Speed (bytes/s)", table: "Intents"))
    var downloadSpeed: Int
    @Property(
        title: LocalizedStringResource(
            "serverInfoEntity.uploadSpeed.property", defaultValue: "Upload Speed (bytes/s)", table: "Intents"))
    var uploadSpeed: Int
    @Property(
        title: LocalizedStringResource(
            "serverInfoEntity.turtleMode.property", defaultValue: "Turtle Mode Active", table: "Intents"))
    var turtleModeActive: Bool
    /// A real file-size measurement, so Shortcuts can convert it and shows units,
    /// instead of a bare byte count plus a duplicate humanized string.
    @Property(
        title: LocalizedStringResource(
            "serverInfoEntity.freeSpace.property", defaultValue: "Free Space", table: "Intents")) var freeSpace:
        Measurement<UnitInformationStorage>

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(stringLiteral: summary))
    }

    /// Human-readable one-liner for `displayRepresentation` and tests. Not a
    /// `@Property`, so it doesn't show up as a duplicate in the Shortcuts
    /// variable picker.
    var summary: String {
        let free = ColumnFormatters.humanizedSize(Int64(freeSpace.value))
        let down = ColumnFormatters.humanizedSpeed(Int64(downloadSpeed))
        let up = ColumnFormatters.humanizedSpeed(Int64(uploadSpeed))
        var parts = [
            String(localized: .Intents.serverInfoEntitySummaryTorrentCount(count: torrentCount)),
            String(localized: .Intents.serverInfoEntitySummaryActiveCount(count: activeCount)),
            String(localized: .Intents.serverInfoEntitySummaryPausedCount(count: pausedCount)),
            String(localized: .Intents.serverInfoEntitySummaryDownloadSpeed(speed: down)),
            String(localized: .Intents.serverInfoEntitySummaryUploadSpeed(speed: up)),
            String(localized: .Intents.serverInfoEntitySummaryFreeSpace(size: free)),
        ]
        if turtleModeActive { parts.append(String(localized: .Intents.serverInfoEntitySummaryTurtleOn)) }
        return "\(server): \(parts.joined(separator: " · "))"
    }

    init() {
        server = ""
        serverID = ""
        torrentCount = 0
        activeCount = 0
        pausedCount = 0
        downloadSpeed = 0
        uploadSpeed = 0
        turtleModeActive = false
        freeSpace = Measurement(value: 0, unit: .bytes)
    }

    init(
        stats: SessionStats, server: String, serverID: String, freeSpaceBytes: Int64?,
        turtleModeActive: Bool
    ) {
        self.init()
        self.server = server
        self.serverID = serverID
        torrentCount = stats.torrentCount
        activeCount = stats.activeTorrentCount
        pausedCount = stats.pausedTorrentCount
        downloadSpeed = Int(stats.downloadSpeed)
        uploadSpeed = Int(stats.uploadSpeed)
        self.turtleModeActive = turtleModeActive
        freeSpace = Self.measurement(freeSpaceBytes)
    }

    /// Derived stats for services that don't report `session-stats` (snapshot
    /// replay). Counts and speeds come from the torrent list. Note: the daemon's
    /// `activeTorrentCount` counts every non-stopped torrent, so `activeCount`
    /// here can read lower than `sessionStats()` for the same state.
    init(
        torrents: [Torrent], server: String, serverID: String, freeSpaceBytes: Int64?,
        turtleModeActive: Bool
    ) {
        self.init()
        self.server = server
        self.serverID = serverID
        torrentCount = torrents.count
        activeCount = torrents.filter(\.isActive).count
        pausedCount = torrents.filter(\.isStopped).count
        let down = torrents.reduce(Int64(0)) { $0 + $1.downloadSpeed }
        let up = torrents.reduce(Int64(0)) { $0 + $1.uploadSpeed }
        downloadSpeed = Int(down)
        uploadSpeed = Int(up)
        self.turtleModeActive = turtleModeActive
        freeSpace = Self.measurement(freeSpaceBytes)
    }

    private static func measurement(_ bytes: Int64?) -> Measurement<UnitInformationStorage> {
        Measurement(value: Double(bytes ?? 0), unit: .bytes)
    }
}

/// Reads torrent counts, transfer speeds, free space and turtle state from a
/// Transmission server.
struct GetServerStatsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "getServerInfo.title", defaultValue: "Get Server Info", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "getServerInfo.description",
                defaultValue:
                    "Returns torrent counts, speeds, free space, and turtle mode state from a Transmission server.",
                table: "Intents")
        )
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource("getServerInfo.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<ServerStatsEntity> {
        let environment = try AppEnvironment.require()
        let (profile, service) = try environment.requireService(server)

        let freeSpaceBytes = await service.freeSpace()
        let turtleModeActive = await service.isAlternativeSpeedEnabled()

        // Prefer the daemon's own session-stats; fall back to aggregating the
        // torrent list so replay/snapshot mode (which carries no stats) still
        // answers.
        let stats: ServerStatsEntity
        if let sessionStats = await service.sessionStats() {
            stats = ServerStatsEntity(
                stats: sessionStats, server: profile.label, serverID: profile.id.uuidString,
                freeSpaceBytes: freeSpaceBytes, turtleModeActive: turtleModeActive)
        } else if let torrents = try? await service.torrents() {
            stats = ServerStatsEntity(
                torrents: torrents, server: profile.label, serverID: profile.id.uuidString,
                freeSpaceBytes: freeSpaceBytes, turtleModeActive: turtleModeActive)
        } else {
            throw IntentError(message: String(localized: .Intents.intentErrorServerUnreachable(server: profile.label)))
        }
        return .result(value: stats, dialog: IntentDialog(stringLiteral: stats.summary))
    }
}
