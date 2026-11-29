// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents

/// Makes the core actions available to Siri and Spotlight without the user
/// building a shortcut first.
struct TransmissionSwiftShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .blue }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetServersIntent(),
            phrases: [
                "Get my Transmission servers in \(.applicationName)",
                "List my servers in \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource("getServers.shortTitle", defaultValue: "Get Servers", table: "Intents"),
            systemImageName: "server.rack")
        AppShortcut(
            intent: GetServerStatsIntent(),
            phrases: [
                "Get Transmission server info in \(.applicationName)",
                "Get server stats in \(.applicationName)",
                "Get free space in \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource(
                "getServerInfo.shortTitle", defaultValue: "Server Info", table: "Intents"),
            systemImageName: "chart.bar")
        AppShortcut(
            intent: PauseTorrentsIntent(),
            phrases: [
                "Pause torrents in \(.applicationName)",
                "Pause all torrents in \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource(
                "pauseTorrents.shortTitle", defaultValue: "Pause Torrents", table: "Intents"),
            systemImageName: "pause")
        AppShortcut(
            intent: ResumeTorrentsIntent(),
            phrases: [
                "Resume torrents in \(.applicationName)",
                "Resume all torrents in \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource(
                "resumeTorrents.shortTitle", defaultValue: "Resume Torrents", table: "Intents"),
            systemImageName: "play")
    }
}
