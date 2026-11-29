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
                    Toggle(.Preferences.speedPrefsDownLimitToggle, isOn: boolBinding(\.downLimited))
                    if store.session.effectiveSessionSettings.downLimited {
                        limitRow(label: .Preferences.speedPrefsDownLimitLabel, keyPath: \.downLimitKBps)
                    }
                    Toggle(.Preferences.speedPrefsUpLimitToggle, isOn: boolBinding(\.upLimited))
                    if store.session.effectiveSessionSettings.upLimited {
                        limitRow(label: .Preferences.speedPrefsUpLimitLabel, keyPath: \.upLimitKBps)
                    }
                } header: {
                    Text(.Preferences.speedPrefsGlobalSectionTitle)
                } footer: {
                    Text(.Preferences.speedPrefsGlobalFooter)
                }

                Section {
                    Toggle(.Preferences.speedPrefsTurtleToggle, isOn: boolBinding(\.altSpeedEnabled))
                    if store.session.effectiveSessionSettings.altSpeedEnabled {
                        limitRow(label: .Preferences.speedPrefsTurtleDownLabel, keyPath: \.altSpeedDownKBps)
                        limitRow(label: .Preferences.speedPrefsTurtleUpLabel, keyPath: \.altSpeedUpKBps)
                    }
                    Toggle(.Preferences.speedPrefsTurtleScheduleToggle, isOn: boolBinding(\.altSpeedTimeEnabled))
                    if store.session.effectiveSessionSettings.altSpeedTimeEnabled {
                        TurtleTimeRow(
                            begin: intBinding(\.altSpeedTimeBeginMinutes), end: intBinding(\.altSpeedTimeEndMinutes))
                        TurtleScheduleDays(mask: intBinding(\.altSpeedTimeDayMask))
                    }
                } header: {
                    Text(.Preferences.speedPrefsTurtleSectionTitle)
                } footer: {
                    Text(.Preferences.speedPrefsTurtleFooter)
                }
            }
            .formStyle(.grouped)
        } else {
            SessionNotConnectedView()
        }
    }

    private func limitRow(label: LocalizedStringResource, keyPath: WritableKeyPath<SessionSettings, Int>) -> some View {
        NumberRow(
            title: label, value: intBinding(keyPath), format: .number,
            unit: ColumnFormatters.kilobyteRateSymbol)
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
