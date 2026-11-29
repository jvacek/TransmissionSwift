// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore

struct NetworkPrefsPane: View {
    @Environment(TorrentStore.self) private var store

    private enum EncryptionChoice: String, CaseIterable {
        case preferred, required, tolerated
    }

    var body: some View {
        if store.isConnected {
            Form {
                Section {
                    NumberRow(
                        title: .Preferences.networkPrefsPeerPortLabel, value: intBinding(\.peerPort),
                        format: .number.grouping(.never))
                    Toggle(.Preferences.networkPrefsRandomPortToggle, isOn: boolBinding(\.peerPortRandomOnStart))
                    Toggle(.Preferences.networkPrefsPortForwardingToggle, isOn: boolBinding(\.portForwardingEnabled))
                    LabeledContent(.Preferences.networkPrefsPortStatusLabel) {
                        portStatusRow
                    }
                } header: {
                    Text(.Preferences.networkPrefsConnectionsSectionTitle)
                } footer: {
                    Text(.Preferences.networkPrefsConnectionsFooter)
                }

                Section {
                    LabeledContent(.Preferences.networkPrefsEncryptionLabel) {
                        Picker(.Preferences.networkPrefsEncryptionLabel, selection: encryptionBinding) {
                            Text(.Preferences.networkPrefsEncryptionPreferred).tag(EncryptionChoice.preferred)
                            Text(.Preferences.networkPrefsEncryptionRequired).tag(EncryptionChoice.required)
                            Text(.Preferences.networkPrefsEncryptionTolerated).tag(EncryptionChoice.tolerated)
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    Toggle(.Preferences.networkPrefsBlocklistToggle, isOn: boolBinding(\.blocklistEnabled))
                    if store.session.effectiveSessionSettings.blocklistEnabled {
                        TextField(.Preferences.networkPrefsBlocklistURLField, text: stringBinding(\.blocklistURL))
                            .font(.monospaced(.body)())
                    }
                } header: {
                    Text(.Preferences.networkPrefsPrivacySectionTitle)
                }

                Section {
                    Toggle(.Preferences.networkPrefsProtocolPexToggle, isOn: boolBinding(\.pexEnabled))
                    Toggle(.Preferences.networkPrefsProtocolDhtToggle, isOn: boolBinding(\.dhtEnabled))
                    Toggle(.Preferences.networkPrefsProtocolUtpToggle, isOn: boolBinding(\.utpEnabled))
                    Toggle(.Preferences.networkPrefsProtocolLpdToggle, isOn: boolBinding(\.lpdEnabled))
                } header: {
                    Text(.Preferences.networkPrefsProtocolSectionTitle)
                }
            }
            .formStyle(.grouped)
        } else {
            SessionNotConnectedView()
        }
    }

    private var portStatusRow: some View {
        HStack {
            switch store.session.portIsOpen {
            case .some(true):
                Label(.Preferences.networkPrefsPortStatusOpen, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .some(false):
                Label(.Preferences.networkPrefsPortStatusClosed, systemImage: "xmark.circle.fill")
                    .foregroundStyle(.red)
            case .none:
                Text(.Preferences.networkPrefsPortStatusNotTested)
                    .foregroundStyle(.secondary)
            }
            Button {
                Task { await store.session.testPort() }
            } label: {
                Label(.Preferences.networkPrefsPortStatusTestButton, systemImage: "arrow.clockwise")
                    .labelStyle(.titleAndIcon)
            }
            .controlSize(.small)
        }
    }

    private var encryptionBinding: Binding<EncryptionChoice> {
        Binding(
            get: {
                EncryptionChoice(rawValue: store.session.effectiveSessionSettings.encryption.rawValue) ?? .preferred
            },
            set: { choice in
                let value: SessionEncryption
                switch choice {
                case .required: value = .required
                case .preferred: value = .preferred
                case .tolerated: value = .tolerated
                }
                Task { await store.session.updateSessionSettings { $0.encryption = value } }
            }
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
#Preview("Network — Connected") {
    NetworkPrefsPane()
        .environment(prefsPreviewStore)
        .frame(width: 480, height: 1000)
}
#endif

#if DEBUG
#Preview("Session — Not Connected") {
    NetworkPrefsPane()
        .environment(prefsDisconnectedPreviewStore)
        .frame(width: 480, height: 360)
}
#endif
