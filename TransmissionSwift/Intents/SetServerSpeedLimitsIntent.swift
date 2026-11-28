// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Sets a server's global (non-turtle) download and upload speed limits, in
/// kB/s, and whether each limit is enforced.

struct SetServerSpeedLimitsIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Server Speed Limits"
    static var description: IntentDescription? {
        IntentDescription(
            "Sets the server's global download and upload speed limits.")
    }
    static let openAppWhenRun = false

    @Parameter(title: "Server")
    var server: ServerEntity?

    @Parameter(title: "Limit Download Speed")
    var downloadLimited: Bool?

    @Parameter(title: "Download Limit", description: "In kilobytes per second.")
    var downloadLimitKBps: Int?

    @Parameter(title: "Limit Upload Speed")
    var uploadLimited: Bool?

    @Parameter(title: "Upload Limit", description: "In kilobytes per second.")
    var uploadLimitKBps: Int?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, service) = try environment.requireService(server)
        guard let mutations = service.mutations else {
            throw IntentError(message: String(localized: "This server is read-only."))
        }

        var patch = SessionSettingsPatch()
        patch.downLimited = downloadLimited
        patch.downLimitKBps = downloadLimitKBps
        patch.upLimited = uploadLimited
        patch.upLimitKBps = uploadLimitKBps
        guard !patch.isEmpty else {
            throw IntentError(message: String(localized: "No speed-limit changes were specified."))
        }
        // Enabling a limit without a value would leave the daemon at 0 kB/s
        // (blocked, not unlimited), so require the value.
        if downloadLimited == true, downloadLimitKBps == nil {
            throw IntentError(message: String(localized: "Set a download limit value, or turn the download limit off."))
        }
        if uploadLimited == true, uploadLimitKBps == nil {
            throw IntentError(message: String(localized: "Set an upload limit value, or turn the upload limit off."))
        }

        do {
            try await mutations.applySessionSettings(patch)
        } catch {
            throw IntentError(message: error.localizedDescription)
        }
        return .result(dialog: "Updated speed limits on \(profile.label).")
    }
}
