// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore

struct SpeedPrefsPane: View {
    @Environment(TorrentStore.self) private var store

    var body: some View {
        if store.isConnected {
            Form {
                Section {
                    Toggle("Enable global download limit", isOn: boolBinding(\.downLimited))
                    if store.session.effectiveSessionSettings.downLimited {
                        limitRow(label: "Download limit", keyPath: \.downLimitKBps)
                    }
                    Toggle("Enable global upload limit", isOn: boolBinding(\.upLimited))
                    if store.session.effectiveSessionSettings.upLimited {
                        limitRow(label: "Upload limit", keyPath: \.upLimitKBps)
                    }
                } header: {
                    Text("Global Limits")
                } footer: {
                    Text("Applied to every torrent unless it overrides them.")
                }

                Section {
                    Toggle("Enable alternative (turtle) speed limits", isOn: boolBinding(\.altSpeedEnabled))
                    if store.session.effectiveSessionSettings.altSpeedEnabled {
                        limitRow(label: "Turtle download", keyPath: \.altSpeedDownKBps)
                        limitRow(label: "Turtle upload", keyPath: \.altSpeedUpKBps)
                    }
                    Toggle("Enable scheduled turtle times", isOn: boolBinding(\.altSpeedTimeEnabled))
                    if store.session.effectiveSessionSettings.altSpeedTimeEnabled {
                        TurtleTimeRow(
                            begin: intBinding(\.altSpeedTimeBeginMinutes), end: intBinding(\.altSpeedTimeEndMinutes))
                        TurtleScheduleDays(mask: intBinding(\.altSpeedTimeDayMask))
                    }
                } header: {
                    Text("Turtle Schedule")
                } footer: {
                    Text("Turtle speed limits override the global limits while active.")
                }
            }
            .formStyle(.grouped)
        } else {
            SessionNotConnectedView()
        }
    }

    private func limitRow(label: LocalizedStringKey, keyPath: WritableKeyPath<SessionSettings, Int>) -> some View {
        LabeledContent(label) {
            HStack(spacing: 4) {
                TextField("", value: intBinding(keyPath), format: .number)
                    .frame(width: 60)
                    .multilineTextAlignment(.trailing)
                Text("KB/s").foregroundStyle(.secondary)
            }
        }
    }

    private func boolBinding(_ keyPath: WritableKeyPath<SessionSettings, Bool>) -> Binding<Bool> {
        store.session.binding(keyPath: keyPath)
    }

    private func intBinding(_ keyPath: WritableKeyPath<SessionSettings, Int>) -> Binding<Int> {
        store.session.binding(keyPath: keyPath)
    }
}

#if DEBUG
#Preview("Speed — Connected") {
    SpeedPrefsPane()
        .environment(prefsPreviewStore)
        .frame(width: 480, height: 540)
}
#endif
