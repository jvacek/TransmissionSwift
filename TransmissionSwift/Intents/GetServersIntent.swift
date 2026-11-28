// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Returns the configured servers as entities, so a shortcut can choose one or
/// loop over them.
struct GetServersIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Servers"
    static var description: IntentDescription? {
        IntentDescription(
            "Returns the Transmission servers set up in the app, so a shortcut can pick one or loop over them."
        )
    }
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<[ServerEntity]> & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let profiles = environment.profiles().profiles
        let servers = profiles.map(ServerEntity.init(profile:))
        await SpotlightIndexer.indexServers(profiles)
        // shortcut: English one/other only; a String Catalog plural variant
        // replaces this pair when translations start.
        guard !servers.isEmpty else {
            return .result(value: servers, dialog: "No Transmission servers are configured.")
        }
        let dialog: IntentDialog =
            servers.count == 1 ? "1 server." : "\(servers.count) servers."
        return .result(value: servers, dialog: dialog)
    }
}
