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
                Toggle(.Preferences.generalPrefsShowAddDialogToggle, isOn: $showAddDialog)
                Toggle(.Preferences.generalPrefsDeleteTorrentFileToggle, isOn: $deleteTorrentFileAfterAdding)
            } header: {
                Text(.Preferences.generalPrefsDownloadsSectionTitle)
            } footer: {
                Text(
                    .Preferences.generalPrefsDownloadsFooter
                )
            }
            Section {
                secondsRow(
                    .Preferences.generalPrefsRefreshFullListLabel, value: $pollingInterval,
                    description: .Preferences.generalPrefsRefreshFullListCaption,
                    help:
                        .Preferences.generalPrefsRefreshFullListHelp(
                            minimum: Int(PollingIntervals.refresh.lowerBound),
                            maximum: Int(PollingIntervals.refresh.upperBound))
                )
                secondsRow(
                    .Preferences.generalPrefsRefreshIncrementalLabel, value: $incrementalPollingInterval,
                    description: .Preferences.generalPrefsRefreshIncrementalCaption,
                    help:
                        .Preferences.generalPrefsRefreshIncrementalHelp(
                            minimum: Int(PollingIntervals.incremental.lowerBound),
                            maximum: Int(PollingIntervals.incremental.upperBound))
                )
                secondsRow(
                    .Preferences.generalPrefsRefreshFreeSpaceLabel, value: $freeSpaceInterval,
                    description: .Preferences.generalPrefsRefreshFreeSpaceCaption,
                    help:
                        .Preferences.generalPrefsRefreshFreeSpaceHelp(
                            minimum: Int(PollingIntervals.freeSpace.lowerBound),
                            maximum: Int(PollingIntervals.freeSpace.upperBound))
                )
            } header: {
                Text(.Preferences.generalPrefsRefreshSectionTitle)
            }
            Section(.Preferences.generalPrefsSidebarSectionTitle) {
                Toggle(.Preferences.generalPrefsSidebarFaviconsToggle, isOn: $fetchFavicons)
                    .onChange(of: fetchFavicons) { _, newValue in
                        favicons.setEnabled(newValue)
                    }
            }
            Section {
                Toggle(.Preferences.generalPrefsPeersFlagsToggle, isOn: $showPeerFlags)
                    .onChange(of: showPeerFlags) { _, newValue in
                        geoip.setEnabled(newValue)
                    }
                Picker(.Preferences.generalPrefsPeersGeoIPUpdatesPicker, selection: $geoIPRefresh) {
                    ForEach(GeoIPRefreshFrequency.allCases, id: \.self) { frequency in
                        Text(frequency.displayLabel).tag(frequency)
                    }
                }
                .onChange(of: geoIPRefresh) { _, newValue in
                    geoip.setRefreshFrequency(newValue)
                }
                .disabled(!showPeerFlags)
            } header: {
                Text(.Preferences.generalPrefsPeersSectionTitle)
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        .Preferences.generalPrefsPeersFooter
                    )
                    Link(.Preferences.generalPrefsPeersDbipLink, destination: URL(string: "https://db-ip.com")!)
                }
                .font(.caption)
            }
            Section(.Preferences.generalPrefsApplicationSectionTitle) {
                Toggle(.Preferences.generalPrefsApplicationBadgeToggle, isOn: $badgeAppIcon)
                Toggle(.Preferences.generalPrefsApplicationStartMinimisedToggle, isOn: $startMinimized)
                Toggle(.Preferences.generalPrefsApplicationConfirmRemoveToggle, isOn: $confirmRemove)
            }
            Section(.Preferences.generalPrefsStatusBarSectionTitle) {
                Toggle(.Preferences.generalPrefsStatusBarDonateToggle, isOn: $showDonateButton)
                Toggle(.Preferences.generalPrefsStatusBarBugReportToggle, isOn: $showBugReportButton)
            }
            Section {
                Toggle(.Preferences.generalPrefsDiagnosticsCrashReportsToggle, isOn: $sendCrashReports)
                    .onChange(of: sendCrashReports) { _, newValue in
                        CrashReporting.setConsent(enabled: newValue)
                    }
            } header: {
                Text(.Preferences.generalPrefsDiagnosticsSectionTitle)
            } footer: {
                Text(.Preferences.generalPrefsDiagnosticsFooter(privacySummary: CrashReporting.privacySummary))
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

    private func secondsRow(
        _ title: LocalizedStringResource, value: Binding<Double>, description: LocalizedStringResource,
        help: LocalizedStringResource
    ) -> some View {
        NumberRow(
            title: title, value: value, format: .number.precision(.fractionLength(0)),
            unit: UnitDuration.seconds.symbol, description: description
        )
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
