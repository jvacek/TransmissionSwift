// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Pauses torrents on a server. Leave Torrents empty to pause them all.
struct PauseTorrentsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "pauseTorrents.title", defaultValue: "Pause Torrents", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "pauseTorrents.description",
                defaultValue: "Pauses torrents on a Transmission server. Leave Torrents empty to pause them all.",
                table: "Intents"))
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource("pauseTorrents.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("pauseTorrents.torrents.parameter", defaultValue: "Torrents", table: "Intents"))
    var torrents: [TorrentEntity]?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, mutations, targets) = try await environment.mutableTargets(
            server: server, torrents: torrents)
        do {
            try await mutations.stop(targets.map(\.id))
        } catch {
            throw IntentError(message: error.localizedDescription)
        }
        let dialog = IntentDialog(
            stringLiteral: String(localized: .Intents.pauseTorrentsResult(count: targets.count, server: profile.label)))
        return .result(dialog: dialog)
    }
}

/// Resumes torrents on a server. Leave Torrents empty to resume them all.
struct ResumeTorrentsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "resumeTorrents.title", defaultValue: "Resume Torrents", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "resumeTorrents.description",
                defaultValue: "Resumes torrents on a Transmission server. Leave Torrents empty to resume them all.",
                table: "Intents"))
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource("resumeTorrents.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("resumeTorrents.torrents.parameter", defaultValue: "Torrents", table: "Intents"))
    var torrents: [TorrentEntity]?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, mutations, targets) = try await environment.mutableTargets(
            server: server, torrents: torrents)
        do {
            try await mutations.start(targets.map(\.id))
        } catch {
            throw IntentError(message: error.localizedDescription)
        }
        let dialog = IntentDialog(
            stringLiteral: String(localized: .Intents.resumeTorrentsResult(count: targets.count, server: profile.label))
        )
        return .result(dialog: dialog)
    }
}
