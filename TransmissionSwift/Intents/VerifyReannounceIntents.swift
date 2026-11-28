// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Re-checks the local data of torrents on a server.
struct VerifyTorrentsIntent: AppIntent {
    static let title: LocalizedStringResource = "Verify Torrents"
    static var description: IntentDescription? {
        IntentDescription(
            "Re-checks the local data of the torrents you pick. Pick at least one: verifying a whole library can stall the daemon."
        )
    }
    static let openAppWhenRun = false

    @Parameter(title: "Server")
    var server: ServerEntity?

    @Parameter(title: "Torrents")
    var torrents: [TorrentEntity]

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, mutations, targets) = try await environment.mutableTargets(
            server: server, torrents: torrents)
        do {
            try await mutations.verify(targets.map(\.id))
        } catch {
            throw IntentError(message: error.localizedDescription)
        }
        // shortcut: English one/other only; a String Catalog plural variant
        // replaces this pair when translations start.
        let dialog: IntentDialog =
            targets.count == 1
            ? "Verifying 1 torrent on \(profile.label)."
            : "Verifying \(targets.count) torrents on \(profile.label)."
        return .result(dialog: dialog)
    }
}

/// Asks the trackers for more peers (reannounce).
struct ReannounceTorrentsIntent: AppIntent {
    static let title: LocalizedStringResource = "Reannounce Torrents"
    static var description: IntentDescription? {
        IntentDescription(
            "Asks the trackers for more peers for the torrents you pick. Pick at least one: re-announcing a whole library can stall the daemon."
        )
    }
    static let openAppWhenRun = false

    @Parameter(title: "Server")
    var server: ServerEntity?

    @Parameter(title: "Torrents")
    var torrents: [TorrentEntity]

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, mutations, targets) = try await environment.mutableTargets(
            server: server, torrents: torrents)
        do {
            try await mutations.reannounce(targets.map(\.id))
        } catch {
            throw IntentError(message: error.localizedDescription)
        }
        // shortcut: English one/other only; a String Catalog plural variant
        // replaces this pair when translations start.
        let dialog: IntentDialog =
            targets.count == 1
            ? "Reannounced 1 torrent on \(profile.label)."
            : "Reannounced \(targets.count) torrents on \(profile.label)."
        return .result(dialog: dialog)
    }
}
