// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore
import TransmissionRPC

struct ContentView: View {
    @Environment(ServerProfileStore.self) private var profileStore
    @Environment(TorrentStore.self) private var torrentStore
    @Environment(\.scenePhase) private var scenePhase
    /// True when replaying a captured snapshot file (`--snapshot`).
    let snapshotMode: Bool
    /// True for non-interactive sessions (snapshot replay, ephemeral test
    /// profiles) where the first-run splash must not appear.
    let disableOnboarding: Bool

    @State private var hasAppeared = false
    @State private var showsCrashReportingConsent = false

    /// Owned by `TransmissionSwiftApp`, not this view: closing and reopening the
    /// main window must not rebuild the connection flow or re-read the Keychain.
    let connection: ConnectionCoordinator

    init(
        connection: ConnectionCoordinator, snapshotMode: Bool, disableOnboarding: Bool
    ) {
        self.snapshotMode = snapshotMode
        self.disableOnboarding = disableOnboarding
        self.connection = connection
    }

    var body: some View {
        Group {
            if snapshotMode {
                // Replay: frozen, read-only state from the snapshot file. No
                // connect task — the service is already the snapshot source.
                MainWindow()
            } else {
                // Always render the main window — when no profile exists it shows
                // a "No Servers" empty state pointing at Settings, so onboarding
                // lives in one window instead of a separate page. Removing the
                // last profile flips the id to nil, which drops the connection.
                MainWindow()
                    .task(id: profileStore.activeProfile?.id) {
                        guard let profile = profileStore.activeProfile else {
                            connection.disconnect()
                            return
                        }
                        await connection.connect(to: profile)
                    }
            }
        }
        .overlay {
            if showsCrashReportingConsent {
                CrashReportingConsentView { enabled in
                    CrashReporting.setConsent(enabled: enabled)
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showsCrashReportingConsent = false
                    }
                }
            }
        }
        .onChange(of: scenePhase) { _, new in
            if new == .background || new == .inactive {
                torrentStore.pausePolling()
            } else if new == .active {
                torrentStore.resumePolling()
            }
        }
        // Stop sharing the live service with App Intents once the app drops the
        // connection; otherwise an intent keeps talking to a dead connection.
        .onChange(of: torrentStore.connection) { _, new in
            connection.connectionStateChanged(new)
        }
        // A hidden or covered window keeps its scene phase, so it needs its own
        // signal: nobody sees the per-second changes, only the Dock badge.
        .task {
            let changes = NotificationCenter.default.notifications(
                named: NSApplication.didChangeOcclusionStateNotification
            ).map { _ in }
            await torrentStore.setReducedPolling(!NSApp.occlusionState.contains(.visible))
            for await _ in changes {
                await torrentStore.setReducedPolling(!NSApp.occlusionState.contains(.visible))
            }
        }
        .onDisappear { torrentStore.pausePolling() }
        .onAppear {
            if hasAppeared { torrentStore.resumePolling() }
            hasAppeared = true
            showsCrashReportingConsent = shouldOfferCrashReportingConsent
        }
        // Load counters for crash reports. The closure is called from the
        // sampler, not from `body`, so it adds no observation of the list.
        .task {
            CrashReporting.trackRuntimeLoad { torrentStore.list.torrents.count }
        }
        // Donate the server list to Spotlight at launch and on every add,
        // rename, duplicate or removal. (Torrents are donated by Get Torrents
        // to avoid indexing on every poll.)
        .task(id: profileStore.profiles) { await SpotlightIndexer.indexServers(profileStore.profiles) }
        .environment(connection)
    }

    /// Show the first-run splash only for a real, interactive, DSN-carrying
    /// build that has not answered yet. The answer is persisted by
    /// `CrashReporting.setConsent`, so this stays false afterwards.
    private var shouldOfferCrashReportingConsent: Bool {
        !disableOnboarding && !AppProcess.isXcodeAuxiliary && CrashReporting.isConfigured
            && CrashReporting.needsConsent
    }
}

// MARK: - First-run crash-reporting consent

/// The first-run splash. Explains the opt-in in one breath and lets the user
/// enable or decline. `onDecision` persists the answer and dismisses.
private struct CrashReportingConsentView: View {
    let onDecision: (Bool) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "ladybug.fill")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(.App.crashConsentTitle)
                .font(.title2.weight(.semibold))
            Text(.App.crashConsentMessage(privacySummary: CrashReporting.privacySummary))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            Text(.App.crashConsentSettingsCaption)
                .font(.footnote)
                .foregroundStyle(.tertiary)
            HStack(spacing: 12) {
                Button(.App.crashConsentDeclineButton) { onDecision(false) }
                    .accessibilityIdentifier("crashConsent.decline")
                Button(.App.crashConsentEnableButton) { onDecision(true) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("crashConsent.accept")
            }
            .padding(.top, 4)
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
        .contentShape(Rectangle())
    }
}
