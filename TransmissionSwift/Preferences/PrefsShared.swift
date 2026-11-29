// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore

#if DEBUG
import TransmissionTestSupport
#endif

// MARK: - Session-not-connected gate

/// Shown in place of the Speed / Network / Transfers form while there is no live
/// daemon connection to read or write session settings from.
struct SessionNotConnectedView: View {
    var body: some View {
        ContentUnavailableView {
            Label(.Preferences.sessionNotConnectedTitle, systemImage: "bolt.horizontal")
        } description: {
            Text(.Preferences.sessionNotConnectedMessage)
        }
    }
}

// MARK: - Turtle schedule rows

struct TurtleTimeRow: View {
    @Binding var begin: Int
    @Binding var end: Int

    var body: some View {
        HStack(spacing: 4) {
            Text(.Preferences.turtleScheduleActiveWindowLabel)
            Spacer()
            HStack(spacing: 2) {
                TimeField(minutes: $begin)
                Text(verbatim: "–").foregroundStyle(.secondary)
                TimeField(minutes: $end)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct TimeField: View {
    @Binding var minutes: Int

    var body: some View {
        DatePicker(selection: dateBinding, displayedComponents: .hourAndMinute) {
            EmptyView()
        }
        .labelsHidden()
        .frame(width: 88)
    }

    private var dateBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { newValue in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                minutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
            }
        )
    }
}

struct TurtleScheduleDays: View {
    @Binding var mask: Int

    // The daemon's day mask starts at Sunday, as Gregorian weekday symbols do in every locale.
    private let weekdays: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .autoupdatingCurrent
        return calendar.shortStandaloneWeekdaySymbols
    }()

    var body: some View {
        LabeledContent(.Preferences.turtleScheduleActiveDaysLabel) {
            HStack(spacing: 4) {
                ForEach(0..<7) { day in
                    let bit = 1 << day
                    Toggle(
                        weekdays[day],
                        isOn: Binding(
                            get: { mask & bit != 0 },
                            set: { on in
                                if on { mask |= bit } else { mask &= ~bit }
                            }
                        )
                    )
                    .toggleStyle(.button)
                    .controlSize(.mini)
                }
            }
        }
    }
}

// MARK: - Session-setting bindings

/// App-target convenience for binding a `SessionSettings` field to the daemon:
/// reads the store's current value (defaulted when disconnected), and writes
/// through `updateSessionSettings` (which diffs to a partial `session-set`).
/// Lives in the app target because `Binding` is SwiftUI.
extension SessionModel {
    /// The daemon's session settings, falling back to the realistic sample so a
    /// connected-but-still-loading store (or a preview) renders populated forms.
    var effectiveSessionSettings: SessionSettings { settings ?? .sample }

    func binding(keyPath: WritableKeyPath<SessionSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { self.settings?[keyPath: keyPath] ?? SessionSettings.sample[keyPath: keyPath] },
            set: { newValue in Task { await self.updateSessionSettings { $0[keyPath: keyPath] = newValue } } }
        )
    }

    func binding(keyPath: WritableKeyPath<SessionSettings, Int>) -> Binding<Int> {
        Binding(
            get: { self.settings?[keyPath: keyPath] ?? SessionSettings.sample[keyPath: keyPath] },
            set: { newValue in Task { await self.updateSessionSettings { $0[keyPath: keyPath] = newValue } } }
        )
    }

    func binding(keyPath: WritableKeyPath<SessionSettings, Double>) -> Binding<Double> {
        Binding(
            get: { self.settings?[keyPath: keyPath] ?? SessionSettings.sample[keyPath: keyPath] },
            set: { newValue in Task { await self.updateSessionSettings { $0[keyPath: keyPath] = newValue } } }
        )
    }

    func binding(keyPath: WritableKeyPath<SessionSettings, String>) -> Binding<String> {
        Binding(
            get: { self.settings?[keyPath: keyPath] ?? SessionSettings.sample[keyPath: keyPath] },
            set: { newValue in Task { await self.updateSessionSettings { $0[keyPath: keyPath] = newValue } } }
        )
    }
}

/// A numeric settings row: label leading, a bordered field and an optional
/// unit trailing. A grouped `Form` restyles a row whose content is a lone
/// `TextField`: borderless, taller, and with the field's own title drawn
/// beside the value. Keeping the field in a stack with its title hidden
/// avoids all three, and the hidden title still names it for VoiceOver.
struct NumberRow<Format: ParseableFormatStyle>: View where Format.FormatOutput == String {
    let title: LocalizedStringResource
    @Binding var value: Format.FormatInput
    let format: Format
    /// A resolved unit symbol, such as `kB/s`. Units come from the platform
    /// (`Unit.symbol`), never from the catalogue, so they are not copy.
    var unit: String? = nil
    /// Shown under the title in secondary text, as the form styles a second label line.
    var description: LocalizedStringResource? = nil

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                TextField(title, value: $value, format: format)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 64)
                if let unit {
                    Text(unit).foregroundStyle(.secondary)
                }
            }
        } label: {
            Text(title)
            if let description {
                Text(description)
            }
        }
    }
}

#if DEBUG
// MARK: - Preview support

/// Shared stores for the per-pane `#Preview`s (each pane's preview is defined in
/// that pane's own file). Internal so any preferences file can reference them.
/// Previews run on the main actor, so building the `@MainActor` stores at file
/// scope is safe. The connected store backs a mock whose `sessionSettings` is
/// `SessionSettings.sample`, so the connected previews render populated forms.

let prefsPreviewStore: TorrentStore = {
    let store = TorrentStore(service: MockTorrentService())
    store.simulateConnection(.connected)
    return store
}()

let prefsDisconnectedPreviewStore: TorrentStore = {
    let store = TorrentStore(service: MockTorrentService())
    store.simulateConnection(.disconnected(reason: "offline"))
    // The store's init task auto-connects when the mock stream yields; pausing
    // polling before the task runs keeps it in the disconnected state.
    store.pausePolling()
    return store
}()

let prefsPreviewProfileStore: ServerProfileStore = {
    let store = ServerProfileStore(
        fileURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("servers-preview-\(UUID().uuidString).json"))
    try? store.add(ServerProfile(label: "Home NAS", host: "192.168.1.2", port: 9091))
    try? store.add(ServerProfile(label: "Seedbox", host: "seedbox.example.com", port: 9091))
    try? store.setActive(store.profiles.first!.id)
    return store
}()

let prefsPreviewMappingStore: OpenMappingStore = {
    let store = OpenMappingStore(
        fileURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("mappings-preview-\(UUID().uuidString).json"))
    return store
}()
#endif
