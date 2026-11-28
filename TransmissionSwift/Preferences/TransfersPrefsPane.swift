// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore

struct TransfersPrefsPane: View {
    @Environment(TorrentStore.self) private var store

    var body: some View {
        if store.isConnected {
            Form {
                Section {
                    // Titled and labels-hidden for the same reason as `NumberRow`.
                    // Same shape as `NumberRow`: a grouped Form restyles a bare
                    // TextField row, so the field sits in a stack with its title hidden.
                    LabeledContent("Default folder") {
                        HStack {
                            TextField("Default folder", text: stringBinding(\.downloadDirectory))
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .monospaced()
                                .frame(maxWidth: 280)
                        }
                    }
                } header: {
                    Text("Downloads")
                } footer: {
                    Text("New torrents go here unless you pick another destination.")
                }

                Section {
                    Toggle("Stop seeding at ratio", isOn: boolBinding(\.seedRatioLimited))
                    if store.session.effectiveSessionSettings.seedRatioLimited {
                        NumberRow(title: "Ratio", value: ratioBinding, format: .number.precision(.fractionLength(1)))
                    }
                    Toggle("Stop seeding when idle", isOn: boolBinding(\.idleSeedingLimitEnabled))
                    if store.session.effectiveSessionSettings.idleSeedingLimitEnabled {
                        NumberRow(
                            title: "Idle for", value: intBinding(\.idleSeedingLimitMinutes), format: .number,
                            unit: "min")
                    }
                } header: {
                    Text("Global Seeding Defaults")
                } footer: {
                    Text("The defaults applied to torrents set to “use global”.")
                }

                Section {
                    Toggle("Limit simultaneous downloads", isOn: boolBinding(\.downloadQueueEnabled))
                    if store.session.effectiveSessionSettings.downloadQueueEnabled {
                        NumberRow(title: "Download queue", value: intBinding(\.downloadQueueSize), format: .number)
                    }
                    Toggle("Limit simultaneous seeds", isOn: boolBinding(\.seedQueueEnabled))
                    if store.session.effectiveSessionSettings.seedQueueEnabled {
                        NumberRow(title: "Seed queue", value: intBinding(\.seedQueueSize), format: .number)
                    }
                    Toggle("Treat idle torrents as stalled", isOn: boolBinding(\.queueStalledEnabled))
                    if store.session.effectiveSessionSettings.queueStalledEnabled {
                        NumberRow(
                            title: "Stalled after", value: intBinding(\.queueStalledMinutes), format: .number,
                            unit: "min")
                    }
                } header: {
                    Text("Queue")
                } footer: {
                    Text("How many torrents transfer at once. Stalled torrents don't use a slot.")
                }
            }
            .formStyle(.grouped)
        } else {
            SessionNotConnectedView()
        }
    }

    private var ratioBinding: Binding<Double> {
        Binding(
            get: { store.session.effectiveSessionSettings.seedRatioLimit },
            set: { newValue in Task { await store.session.updateSessionSettings { $0.seedRatioLimit = newValue } } }
        )
    }

    private func boolBinding(_ keyPath: WritableKeyPath<SessionSettings, Bool>) -> Binding<Bool> {
        store.session.binding(keyPath: keyPath)
    }

    private func intBinding(_ keyPath: WritableKeyPath<SessionSettings, Int>) -> Binding<Int> {
        store.session.binding(keyPath: keyPath)
    }

    private func stringBinding(_ keyPath: WritableKeyPath<SessionSettings, String>) -> Binding<String> {
        store.session.binding(keyPath: keyPath)
    }
}

#if DEBUG
#Preview("Transfers — Connected") {
    TransfersPrefsPane()
        .environment(prefsPreviewStore)
        .frame(width: 480, height: 620)
}
#endif
