// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Re-checks the local data of torrents on a server.
struct VerifyTorrentsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "verifyTorrents.title", defaultValue: "Verify Torrents", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "verifyTorrents.description",
                defaultValue:
                    "Re-checks the local data of the torrents you pick. Pick at least one: verifying a whole library can stall the daemon.",
                table: "Intents")
        )
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource("verifyTorrents.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("verifyTorrents.torrents.parameter", defaultValue: "Torrents", table: "Intents"))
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
        let dialog = IntentDialog(
            stringLiteral: String(localized: .Intents.verifyTorrentsResult(count: targets.count, server: profile.label))
        )
        return .result(dialog: dialog)
    }
}

/// Asks the trackers for more peers (reannounce).
struct ReannounceTorrentsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "reannounceTorrents.title", defaultValue: "Reannounce Torrents", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "reannounceTorrents.description",
                defaultValue:
                    "Asks the trackers for more peers for the torrents you pick. Pick at least one: re-announcing a whole library can stall the daemon.",
                table: "Intents")
        )
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource("reannounceTorrents.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource(
            "reannounceTorrents.torrents.parameter", defaultValue: "Torrents", table: "Intents"))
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
        let dialog = IntentDialog(
            stringLiteral: String(
                localized: .Intents.reannounceTorrentsResult(count: targets.count, server: profile.label)))
        return .result(dialog: dialog)
    }
}
