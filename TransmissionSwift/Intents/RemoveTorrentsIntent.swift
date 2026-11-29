// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Removes torrents from a server, optionally deleting their downloaded data.
/// Asks for confirmation first.
struct RemoveTorrentsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "removeTorrents.title", defaultValue: "Remove Torrents", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "removeTorrents.description",
                defaultValue: "Removes torrents from a Transmission server, optionally deleting their downloaded data.",
                table: "Intents")
        )
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource("removeTorrents.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("removeTorrents.torrents.parameter", defaultValue: "Torrents", table: "Intents"))
    var torrents: [TorrentEntity]?

    @Parameter(
        title: LocalizedStringResource(
            "removeTorrents.deleteData.parameter", defaultValue: "Also Delete Downloaded Data", table: "Intents"))
    var deleteData: Bool?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, mutations, targets) = try await environment.mutableTargets(
            server: server, torrents: torrents)

        let delete = deleteData ?? false
        let message = IntentDialog(
            delete
                ? .Intents.removeTorrentsConfirmDeleteData(server: profile.label)
                : .Intents.removeTorrentsConfirm(server: profile.label))
        try await requestConfirmation(dialog: message)

        do {
            try await mutations.remove(targets.map(\.id), deleteLocalData: delete)
        } catch {
            throw IntentError(message: error.localizedDescription)
        }
        await SpotlightIndexer.deleteTorrents(
            ids: targets.map { "\(profile.id.uuidString)/\($0.id)" },
            serverID: profile.id.uuidString)
        let dialog = IntentDialog(
            stringLiteral: String(
                localized: .Intents.removeTorrentsResult(count: targets.count, server: profile.label)))
        return .result(dialog: dialog)
    }
}
