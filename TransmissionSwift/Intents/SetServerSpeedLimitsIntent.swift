// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Sets a server's global (non-turtle) download and upload speed limits, in
/// kB/s, and whether each limit is enforced.

struct SetServerSpeedLimitsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "setServerSpeedLimits.title", defaultValue: "Set Server Speed Limits", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "setServerSpeedLimits.description",
                defaultValue: "Sets the server's global download and upload speed limits.", table: "Intents"))
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource(
            "setServerSpeedLimits.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource(
            "setServerSpeedLimits.limitDownload.parameter", defaultValue: "Limit Download Speed", table: "Intents"))
    var downloadLimited: Bool?

    @Parameter(
        title: LocalizedStringResource(
            "setServerSpeedLimits.downloadLimit.parameter", defaultValue: "Download Limit", table: "Intents"),
        description: LocalizedStringResource(
            "setServerSpeedLimits.speedLimit.parameterDescription", defaultValue: "In kilobytes per second.",
            table: "Intents"))
    var downloadLimitKBps: Int?

    @Parameter(
        title: LocalizedStringResource(
            "setServerSpeedLimits.limitUpload.parameter", defaultValue: "Limit Upload Speed", table: "Intents"))
    var uploadLimited: Bool?

    @Parameter(
        title: LocalizedStringResource(
            "setServerSpeedLimits.uploadLimit.parameter", defaultValue: "Upload Limit", table: "Intents"),
        description: LocalizedStringResource(
            "setServerSpeedLimits.speedLimit.parameterDescription", defaultValue: "In kilobytes per second.",
            table: "Intents"))
    var uploadLimitKBps: Int?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, service) = try environment.requireService(server)
        guard let mutations = service.mutations else {
            throw IntentError(message: String(localized: .Intents.intentErrorReadOnlyServer))
        }

        var patch = SessionSettingsPatch()
        patch.downLimited = downloadLimited
        patch.downLimitKBps = downloadLimitKBps
        patch.upLimited = uploadLimited
        patch.upLimitKBps = uploadLimitKBps
        guard !patch.isEmpty else {
            throw IntentError(message: String(localized: .Intents.speedLimitsErrorNoChanges))
        }
        // Enabling a limit without a value would leave the daemon at 0 kB/s
        // (blocked, not unlimited), so require the value.
        if downloadLimited == true, downloadLimitKBps == nil {
            throw IntentError(message: String(localized: .Intents.speedLimitsErrorDownloadValueMissing))
        }
        if uploadLimited == true, uploadLimitKBps == nil {
            throw IntentError(message: String(localized: .Intents.speedLimitsErrorUploadValueMissing))
        }

        do {
            try await mutations.applySessionSettings(patch)
        } catch {
            throw IntentError(message: error.localizedDescription)
        }
        return .result(dialog: IntentDialog(.Intents.setServerSpeedLimitsResult(server: profile.label)))
    }
}
