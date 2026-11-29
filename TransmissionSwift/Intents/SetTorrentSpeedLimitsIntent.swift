// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Sets per-torrent download and upload speed limits, in kB/s. With no torrents
/// chosen, applies to every torrent on the server.

struct SetTorrentSpeedLimitsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "setTorrentSpeedLimits.title", defaultValue: "Set Torrent Speed Limits", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "setTorrentSpeedLimits.description",
                defaultValue: "Sets download and upload speed limits for the torrents you pick.", table: "Intents")
        )
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource(
            "setTorrentSpeedLimits.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource(
            "setTorrentSpeedLimits.torrents.parameter", defaultValue: "Torrents", table: "Intents"))
    var torrents: [TorrentEntity]

    @Parameter(
        title: LocalizedStringResource(
            "setTorrentSpeedLimits.limitDownload.parameter", defaultValue: "Limit Download Speed", table: "Intents"))
    var downloadLimited: Bool?

    @Parameter(
        title: LocalizedStringResource(
            "setTorrentSpeedLimits.downloadLimit.parameter", defaultValue: "Download Limit", table: "Intents"),
        description: LocalizedStringResource(
            "setTorrentSpeedLimits.speedLimit.parameterDescription", defaultValue: "In kilobytes per second.",
            table: "Intents"))
    var downloadLimitKBps: Int?

    @Parameter(
        title: LocalizedStringResource(
            "setTorrentSpeedLimits.limitUpload.parameter", defaultValue: "Limit Upload Speed", table: "Intents"))
    var uploadLimited: Bool?

    @Parameter(
        title: LocalizedStringResource(
            "setTorrentSpeedLimits.uploadLimit.parameter", defaultValue: "Upload Limit", table: "Intents"),
        description: LocalizedStringResource(
            "setTorrentSpeedLimits.speedLimit.parameterDescription", defaultValue: "In kilobytes per second.",
            table: "Intents"))
    var uploadLimitKBps: Int?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var patch = TorrentSpeedLimitPatch()
        patch.downloadLimited = downloadLimited
        patch.downloadLimitKBps = downloadLimitKBps
        patch.uploadLimited = uploadLimited
        patch.uploadLimitKBps = uploadLimitKBps
        guard !patch.isEmpty else {
            throw IntentError(message: String(localized: .Intents.speedLimitsErrorNoChanges))
        }
        // Mirror the server-level intent: enabling a limit without a value is
        // ambiguous (it would silently reuse whatever limit the torrent already
        // carries), so require the value.
        if downloadLimited == true, downloadLimitKBps == nil {
            throw IntentError(message: String(localized: .Intents.speedLimitsErrorDownloadValueMissing))
        }
        if uploadLimited == true, uploadLimitKBps == nil {
            throw IntentError(message: String(localized: .Intents.speedLimitsErrorUploadValueMissing))
        }

        let environment = try AppEnvironment.require()
        let (profile, mutations, targets) = try await environment.mutableTargets(
            server: server, torrents: torrents)

        do {
            try await mutations.setSpeedLimits(targets.map(\.id), patch)
        } catch {
            throw IntentError(message: error.localizedDescription)
        }

        let dialog = IntentDialog(
            stringLiteral: String(
                localized: .Intents.setTorrentSpeedLimitsResult(count: targets.count, server: profile.label)))
        return .result(dialog: dialog)
    }
}
