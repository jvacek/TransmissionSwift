// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Returns the configured servers as entities, so a shortcut can choose one or
/// loop over them.
struct GetServersIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "getServers.title", defaultValue: "Get Servers", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "getServers.description",
                defaultValue:
                    "Returns the Transmission servers set up in the app, so a shortcut can pick one or loop over them.",
                table: "Intents")
        )
    }
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<[ServerEntity]> & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let profiles = environment.profiles().profiles
        let servers = profiles.map(ServerEntity.init(profile:))
        await SpotlightIndexer.indexServers(profiles)
        guard !servers.isEmpty else {
            return .result(value: servers, dialog: IntentDialog(.Intents.getServersResultEmpty))
        }
        let dialog = IntentDialog(
            stringLiteral: String(localized: .Intents.getServersResultCount(count: servers.count)))
        return .result(value: servers, dialog: dialog)
    }
}
