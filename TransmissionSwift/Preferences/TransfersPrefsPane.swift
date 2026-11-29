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
                    // Same shape as `NumberRow`: a grouped Form restyles a bare
                    // TextField row, so the field sits in a stack with its title hidden.
                    LabeledContent(.Preferences.transfersPrefsDefaultFolderLabel) {
                        HStack {
                            TextField(
                                .Preferences.transfersPrefsDefaultFolderLabel, text: stringBinding(\.downloadDirectory)
                            )
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .monospaced()
                            .frame(maxWidth: 280)
                        }
                    }
                } header: {
                    Text(.Preferences.transfersPrefsDownloadsSectionTitle)
                } footer: {
                    Text(.Preferences.transfersPrefsDownloadsFooter)
                }

                Section {
                    Toggle(.Preferences.transfersPrefsSeedRatioToggle, isOn: boolBinding(\.seedRatioLimited))
                    if store.session.effectiveSessionSettings.seedRatioLimited {
                        NumberRow(
                            title: .Preferences.transfersPrefsRatioLabel, value: ratioBinding,
                            format: .number.precision(.fractionLength(1)))
                    }
                    Toggle(.Preferences.transfersPrefsIdleSeedingToggle, isOn: boolBinding(\.idleSeedingLimitEnabled))
                    if store.session.effectiveSessionSettings.idleSeedingLimitEnabled {
                        NumberRow(
                            title: .Preferences.transfersPrefsIdleForLabel,
                            value: intBinding(\.idleSeedingLimitMinutes), format: .number,
                            unit: UnitDuration.minutes.symbol)
                    }
                } header: {
                    Text(.Preferences.transfersPrefsSeedingSectionTitle)
                } footer: {
                    Text(.Preferences.transfersPrefsSeedingFooter)
                }

                Section {
                    Toggle(.Preferences.transfersPrefsDownloadQueueToggle, isOn: boolBinding(\.downloadQueueEnabled))
                    if store.session.effectiveSessionSettings.downloadQueueEnabled {
                        NumberRow(
                            title: .Preferences.transfersPrefsDownloadQueueLabel,
                            value: intBinding(\.downloadQueueSize), format: .number)
                    }
                    Toggle(.Preferences.transfersPrefsSeedQueueToggle, isOn: boolBinding(\.seedQueueEnabled))
                    if store.session.effectiveSessionSettings.seedQueueEnabled {
                        NumberRow(
                            title: .Preferences.transfersPrefsSeedQueueLabel, value: intBinding(\.seedQueueSize),
                            format: .number)
                    }
                    Toggle(.Preferences.transfersPrefsStalledToggle, isOn: boolBinding(\.queueStalledEnabled))
                    if store.session.effectiveSessionSettings.queueStalledEnabled {
                        NumberRow(
                            title: .Preferences.transfersPrefsStalledAfterLabel,
                            value: intBinding(\.queueStalledMinutes), format: .number,
                            unit: UnitDuration.minutes.symbol)
                    }
                } header: {
                    Text(.Preferences.transfersPrefsQueueSectionTitle)
                } footer: {
                    Text(.Preferences.transfersPrefsQueueFooter)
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
