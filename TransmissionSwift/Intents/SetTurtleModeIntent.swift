// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// Turns a server's alternative (turtle) speed limits on or off.
struct SetTurtleModeIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "setTurtleMode.title", defaultValue: "Set Turtle Mode", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "setTurtleMode.description",
                defaultValue: "Turns a Transmission server's alternative (turtle) speed limits on or off.",
                table: "Intents"))
    }
    static let openAppWhenRun = false

    @Parameter(
        title: LocalizedStringResource("setTurtleMode.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("setTurtleMode.enabled.parameter", defaultValue: "Enabled", table: "Intents"))
    var enabled: Bool

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, service) = try environment.requireService(server)
        guard let mutations = service.mutations else {
            throw IntentError(message: String(localized: .Intents.intentErrorReadOnlyServer))
        }
        do {
            try await mutations.setAlternativeSpeedEnabled(enabled)
        } catch {
            throw IntentError(message: error.localizedDescription)
        }
        return .result(
            dialog: IntentDialog(
                enabled
                    ? .Intents.setTurtleModeEnabledResult(server: profile.label)
                    : .Intents.setTurtleModeDisabledResult(server: profile.label)))
    }
}
