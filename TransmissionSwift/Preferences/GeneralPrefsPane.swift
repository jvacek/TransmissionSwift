// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore

struct GeneralPrefsPane: View {
    @AppStorage(PreferenceKeys.showAddDialogBeforeAdding) private var showAddDialog = true
    @AppStorage(PreferenceKeys.deleteTorrentFileAfterAdding) private var deleteTorrentFileAfterAdding = false
    @AppStorage(PreferenceKeys.startMinimized) private var startMinimized = false
    @AppStorage(PreferenceKeys.badgeAppIcon) private var badgeAppIcon = false
    @AppStorage(PreferenceKeys.confirmRemove) private var confirmRemove = true
    @AppStorage(PreferenceKeys.showDonateButton) private var showDonateButton = true
    @AppStorage(PreferenceKeys.showBugReportButton) private var showBugReportButton = true
    @AppStorage(PreferenceKeys.sendCrashReports) private var sendCrashReports = false
    @AppStorage(PreferenceKeys.pollingIntervalSeconds) private var pollingInterval: Double = PollingIntervals
        .defaultRefresh
    @AppStorage(PreferenceKeys.incrementalPollingIntervalSeconds) private var incrementalPollingInterval: Double =
        PollingIntervals.defaultIncremental
    @AppStorage(PreferenceKeys.freeSpaceIntervalSeconds) private var freeSpaceInterval: Double = PollingIntervals
        .defaultFreeSpace
    @AppStorage(PreferenceKeys.fetchTrackerFavicons) private var fetchFavicons = true
    @AppStorage(PreferenceKeys.showPeerCountryFlags) private var showPeerFlags = true
    @AppStorage(PreferenceKeys.geoIPRefreshFrequency) private var geoIPRefresh = GeoIPRefreshFrequency.monthly
    @Environment(FaviconStore.self) private var favicons
    @Environment(GeoIPStore.self) private var geoip

    var body: some View {
        Form {
            Section {
                Toggle("Show dialog before adding a torrent", isOn: $showAddDialog)
                Toggle("Delete .torrent file after adding by default", isOn: $deleteTorrentFileAfterAdding)
            } header: {
                Text("Downloads")
            } footer: {
                Text(
                    "The Add Torrent dialog opens with this checked, and you can turn it off for a single add. Adds that skip the dialog, like drag & drop and “Open With”, always follow this setting. Magnet links have no file to delete."
                )
            }
            Section {
                secondsRow(
                    "Refresh interval", value: $pollingInterval,
                    help:
                        "How often the whole list refreshes, between \(Int(PollingIntervals.refresh.lowerBound)) and \(Int(PollingIntervals.refresh.upperBound)) seconds"
                )
                secondsRow(
                    "Incremental refresh interval", value: $incrementalPollingInterval,
                    help:
                        "How often changed torrents refresh, between \(Int(PollingIntervals.incremental.lowerBound)) and \(Int(PollingIntervals.incremental.upperBound)) seconds and never above the refresh interval"
                )
                secondsRow(
                    "Free space interval", value: $freeSpaceInterval,
                    help:
                        "How often free disk space is re-read, between \(Int(PollingIntervals.freeSpace.lowerBound)) and \(Int(PollingIntervals.freeSpace.upperBound)) seconds"
                )
            } header: {
                Text("Connection")
            } footer: {
                Text(
                    "The full list refreshes at the refresh interval. In between, changed torrents and the inspector refresh at the incremental interval, which never exceeds the refresh interval or 45 seconds. Values are whole seconds."
                )
            }
            Section("Sidebar") {
                Toggle("Fetch tracker favicons", isOn: $fetchFavicons)
                    .onChange(of: fetchFavicons) { _, newValue in
                        favicons.setEnabled(newValue)
                    }
            }
            Section {
                Toggle("Show country flags for peers", isOn: $showPeerFlags)
                    .onChange(of: showPeerFlags) { _, newValue in
                        geoip.setEnabled(newValue)
                    }
                Picker("Country database updates", selection: $geoIPRefresh) {
                    ForEach(GeoIPRefreshFrequency.allCases, id: \.self) { frequency in
                        Text(frequency.displayLabel).tag(frequency)
                    }
                }
                .onChange(of: geoIPRefresh) { _, newValue in
                    geoip.setRefreshFrequency(newValue)
                }
                .disabled(!showPeerFlags)
            } header: {
                Text("Peers")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        "Downloads a public IP-to-country database (about 4.5 MB). DB-IP releases it monthly, so daily or weekly checks usually just confirm it's current. Peer IP addresses never leave your Mac."
                    )
                    Link("IP Geolocation by DB-IP", destination: URL(string: "https://db-ip.com")!)
                }
                .font(.caption)
            }
            Section("Application") {
                Toggle("Badge app icon with active count", isOn: $badgeAppIcon)
                Toggle("Start minimised", isOn: $startMinimized)
                Toggle("Confirm before removing", isOn: $confirmRemove)
            }
            Section("Links on status bar") {
                Toggle("Show donate button", isOn: $showDonateButton)
                Toggle("Show bug report button", isOn: $showBugReportButton)
            }
            Section {
                Toggle("Send anonymous crash reports", isOn: $sendCrashReports)
                    .onChange(of: sendCrashReports) { _, newValue in
                        CrashReporting.setConsent(enabled: newValue)
                    }
            } header: {
                Text("Diagnostics")
            } footer: {
                Text("Crash reports help fix bugs. \(CrashReporting.privacySummary) Off by default.")
            }
        }
        .formStyle(.grouped)
        .onAppear { normalizeIntervals() }
        .onChange(of: pollingInterval) { _, _ in intervalEdited() }
        .onChange(of: incrementalPollingInterval) { _, _ in intervalEdited() }
        .onChange(of: freeSpaceInterval) { _, _ in intervalEdited() }
    }

    /// Every edit, valid or clamped, has to reach a loop that may already be
    /// asleep: a plain 15 -> 20 change is exactly the case that must cut the
    /// current sleep short, so this can't depend on a clamp having fired.
    private func intervalEdited() {
        normalizeIntervals()
        NotificationCenter.default.post(name: PollingIntervals.changed, object: nil)
    }

    /// Keep every field inside the range the service honors, including the
    /// incremental interval's dependence on the refresh interval. Runs after
    /// each edit so no invalid value is ever stored.
    private func normalizeIntervals() {
        let refresh = PollingIntervals.normalized(pollingInterval, to: PollingIntervals.refresh)
        if refresh != pollingInterval {
            pollingInterval = refresh
        }

        let incremental = PollingIntervals.clampedIncremental(
            incrementalPollingInterval, refresh: refresh)
        if incremental != incrementalPollingInterval {
            incrementalPollingInterval = incremental
        }

        let freeSpace = PollingIntervals.normalized(freeSpaceInterval, to: PollingIntervals.freeSpace)
        if freeSpace != freeSpaceInterval {
            freeSpaceInterval = freeSpace
        }
    }

    /// A whole-seconds field with a fixed unit slot, so every interval row has
    /// the same geometry and the numbers line up with each other and with the
    /// switches in the sections above. Laid out by hand because a
    /// `LabeledContent` sizes its content column instead of reaching the row's
    /// trailing edge, which left the fields short of the switches.
    private func secondsRow(_ title: LocalizedStringKey, value: Binding<Double>, help: LocalizedStringKey) -> some View
    {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
            Spacer(minLength: 24)
            TextField("", value: value, format: .number.precision(.fractionLength(0)))
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 60)
                .accessibilityLabel(title)
            Text("^[\(Int(value.wrappedValue)) second](inflect: true)")
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
        }
        .help(help)
    }
}

#if DEBUG
#Preview("General") {
    GeneralPrefsPane()
        .environment(FaviconStore())
        .environment(GeoIPStore())
        .frame(width: 480, height: 1080)
}
#endif
