// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

//
//  TransmissionSwiftApp.swift
//  TransmissionSwift
//
//  Created by Jonas Vacek on 10/06/2026.
//

import AppKit
import Sparkle
import SwiftUI
import TransmissionCore
import os

private let logger = Logger(subsystem: "net.jvacek.TransmissionSwift", category: "App")

@main
struct TransmissionSwiftApp: App {
    /// The main scene's id, and the name AppKit autosaves its frame under.
    static let mainWindowID = "main"
    /// The product name. Not copy, so it stays out of the catalogue.
    static let appName = "TransmissionSwift"

    @State private var profileStore: ServerProfileStore
    @State private var mappingStore: OpenMappingStore
    @State private var torrentStore: TorrentStore
    @State private var connection: ConnectionCoordinator
    @State private var faviconStore = FaviconStore()
    @State private var geoipStore = GeoIPStore()
    @State private var tagColorStore: TagColorStore
    private let snapshotPath: String?
    private let disableOnboarding: Bool
    private let updateService = UpdateService()

    init() {
        UserDefaults.standard.register(defaults: [
            PreferenceKeys.pollingIntervalSeconds: PollingIntervals.defaultRefresh,
            PreferenceKeys.incrementalPollingIntervalSeconds: PollingIntervals.defaultIncremental,
            PreferenceKeys.showAddDialogBeforeAdding: true,
            PreferenceKeys.deleteTorrentFileAfterAdding: false,
            PreferenceKeys.confirmRemove: true,
            PreferenceKeys.badgeAppIcon: false,
            PreferenceKeys.sendCrashReports: false,
        ])
        #if PRERELEASE
        UserDefaults.standard.register(defaults: [PreferenceKeys.includePrereleases: true])
        #endif

        // A frame saved on a display that is gone, or before a resolution
        // change, comes back on every launch; macOS 27 can throw while placing
        // one that no longer fits, killing the app during its first layout.
        let savedFrame = UserDefaults.standard.string(
            forKey: RestoredWindowFrame.key(for: Self.mainWindowID))
        let repairedFrame = RestoredWindowFrame.clampToDisplays(named: Self.mainWindowID)

        let args = CommandLine.arguments

        // Start opt-in crash reporting as early as possible so launch-time
        // crashes are captured; inert until a DSN and the user preference exist.
        CrashReporting.apply()

        // Debug-only crash-reporting verification (see CrashReporting): the
        // first flag crashes after startup, the second hangs once the load
        // sampler has run, the third only boots the SDK so a previously
        // captured crash uploads. None persists anything.
        #if DEBUG
        if args.contains("--crash-test") {
            CrashReporting.startForTesting()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { CrashReporting.crashForTesting() }
        } else if args.contains("--hang-test") {
            CrashReporting.startForTesting()
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { CrashReporting.hangForTesting() }
        } else if args.contains("--crash-test-send") {
            CrashReporting.startForTesting()
        }
        // UI tests on a small display: with all three columns the toolbar holds
        // the window wider than the screen, and a running window keeps that
        // minimum after the sidebar collapses, so start with it hidden. Stored
        // like the user's own choice so ⌃⌘S still toggles it.
        if args.contains("--ui-test-hide-sidebar") {
            UserDefaults.standard.set(false, forKey: PreferenceKeys.sidebarVisible)
        }
        #endif

        WindowLayoutRecorder.shared.start(
            windowID: Self.mainWindowID, savedFrame: savedFrame, repairedFrame: repairedFrame)

        let snapshotPath = Self.parseSnapshotPath(from: args)
        self.snapshotPath = snapshotPath

        // --- profile store
        // Snapshot replay implies ephemeral profiles so the synthetic replay
        // profile never lands in the real servers.json.
        let ephemeral = args.contains("--ephemeral-profiles") || snapshotPath != nil
        // Snapshot replay, ephemeral test profiles and the crash-test hooks are
        // non-interactive: never interrupt them with the first-run consent splash.
        self.disableOnboarding =
            ephemeral || args.contains("--crash-test") || args.contains("--hang-test")
            || args.contains("--crash-test-send")
        let profileURL: URL
        if ephemeral {
            profileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("ephemeral-profiles-\(UUID().uuidString)", isDirectory: true)
                .appendingPathComponent("servers.json")
        } else {
            profileURL =
                (try? ServerProfileStore.defaultFileURL())
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("servers.json")
        }
        let profileStore = ServerProfileStore(fileURL: profileURL)

        // --- mapping store
        // App-wide "Open with…" mappings. First-run migration imports the
        // per-server mappings from servers.json, scoped to their server, so
        // behaviour is unchanged. Ephemeral/snapshot runs use a throwaway file
        // and never migrate.
        let mappingURL: URL
        if ephemeral {
            mappingURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("ephemeral-profiles-\(UUID().uuidString)", isDirectory: true)
                .appendingPathComponent("mappings.json")
        } else {
            mappingURL =
                (try? OpenMappingStore.defaultFileURL())
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("mappings.json")
        }
        let mappingStore: OpenMappingStore
        if !ephemeral, let serversURL = try? ServerProfileStore.defaultFileURL() {
            mappingStore = OpenMappingStore(fileURL: mappingURL, migratingFrom: serversURL)
        } else {
            mappingStore = OpenMappingStore(fileURL: mappingURL)
        }
        self._mappingStore = State(wrappedValue: mappingStore)

        // --- torrent store
        // Snapshot mode decodes the captured file through SnapshotTorrentService
        // (read-only, frozen). Otherwise the store starts on an empty mock; the
        // connect flow swaps in the live RPC service via ConnectionCoordinator.
        let service: any TorrentReading
        var snapshotTagColors: [String: TagColor] = [:]
        var snapshotServerName: String?
        if let snapshotPath {
            do {
                let snapshotService = try SnapshotTorrentService(
                    fileURL: URL(fileURLWithPath: snapshotPath),
                    options: Self.parseReplayOptions(from: args))
                // Colours are captured in the snapshot, so replay shows the same
                // assignments without touching the user's real prefs.
                snapshotTagColors = snapshotService.tagColors
                snapshotServerName = snapshotService.displayServerName
                service = snapshotService
            } catch {
                logger.error(
                    "Snapshot load failed: \(error.localizedDescription, privacy: .public)")
                service = EmptyTorrentService()
            }
        } else {
            service = EmptyTorrentService()
        }
        // Replay sorts in memory, starting from the saved sort, so clicking a
        // header behaves as it does live without overwriting the real preference.
        let store =
            snapshotPath == nil
            ? TorrentStore(service: service)
            : TorrentStore(
                service: service,
                tablePreferences: InMemoryTablePreferencesStore(
                    UserDefaultsTablePreferencesStore().tablePreferences))
        self._torrentStore = State(wrappedValue: store)
        // Owned by the app so closing the main window does not rebuild the
        // connect flow (and re-read the Keychain) when it reopens.
        self._connection = State(wrappedValue: ConnectionCoordinator(store: store))

        // Snapshot replay seeds a synthetic profile so the title bar / server
        // switcher have a label. Prefer the name the snapshot carries (tests set a
        // friendly one); fall back to the filename for captures that don't.
        if let snapshotPath {
            let filename =
                URL(fileURLWithPath: snapshotPath).deletingPathExtension().lastPathComponent
            let label =
                snapshotServerName.flatMap { $0.isEmpty ? nil : $0 } ?? "Snapshot: \(filename)"
            try? profileStore.add(ServerProfile(label: label, host: "snapshot", port: 0))
        }
        self._profileStore = State(wrappedValue: profileStore)

        // Shared with the App Intents (see AppEnvironment). Snapshot replay is
        // the deterministic dataset the intent tests run against.
        AppEnvironment.register(
            AppEnvironment(
                mode: snapshotPath != nil ? .snapshot : .live,
                profileFileURL: profileURL,
                snapshotFileURL: snapshotPath.map { URL(fileURLWithPath: $0) }))

        let tagColorStore = TagColorStore()
        if !snapshotTagColors.isEmpty {
            tagColorStore.seed(snapshotTagColors)
        }
        self._tagColorStore = State(wrappedValue: tagColorStore)
    }

    /// `--snapshot-poll <seconds>` makes replay tick like a live daemon;
    /// `--snapshot-latency <seconds>` delays each simulated response, like a slow
    /// server. Both default to off (a frozen replay).
    static func parseReplayOptions(from args: [String]) -> SnapshotReplayOptions {
        func seconds(after flag: String) -> Duration? {
            guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1),
                let value = Double(args[index + 1]), value >= 0
            else { return nil }
            return .milliseconds(Int(value * 1000))
        }
        return SnapshotReplayOptions(
            pollInterval: seconds(after: "--snapshot-poll").flatMap { $0 > .zero ? $0 : nil },
            latency: seconds(after: "--snapshot-latency") ?? .zero)
    }

    /// Extracts the snapshot path from `--snapshot <path>` or `--snapshot=<path>`.
    private static func parseSnapshotPath(from args: [String]) -> String? {
        if let index = args.firstIndex(of: "--snapshot"), args.indices.contains(index + 1) {
            return args[index + 1]
        }
        if let arg = args.first(where: { $0.hasPrefix("--snapshot=") }) {
            return String(arg.dropFirst("--snapshot=".count))
        }
        return nil
    }

    var body: some Scene {
        Window(Self.appName, id: Self.mainWindowID) {
            ContentView(
                connection: connection,
                snapshotMode: snapshotPath != nil,
                disableOnboarding: disableOnboarding
            )
            .environment(profileStore)
            .environment(mappingStore)
            .environment(torrentStore)
            .environment(faviconStore)
            .environment(geoipStore)
            .environment(tagColorStore)
            .onOpenURL { url in
                // transmissionswift://<serverUUID>/<torrentID> opens the app on a
                // torrent (the URL form of TorrentEntity); magnet: links and
                // double-clicked / "Open With" .torrent files go through the add
                // flow, honouring the "Show dialog before adding" pref.
                if let request = OpenRequest(deepLink: url) {
                    OpenRequestBus.shared.request = request
                } else {
                    torrentStore.addFromExternalURL(url)
                }
            }
        }
        .commands {
            FileCommands(torrentStore: torrentStore)
            EditCommands(torrentStore: torrentStore)
            TorrentCommands(torrentStore: torrentStore)
            ViewCommands(torrentStore: torrentStore)
            AboutCommands(updateService: updateService)
            PreferencesCommands()
            ServerCommands(profileStore: profileStore)
            HelpCommands(torrentStore: torrentStore)
        }

        Window(.App.aboutWindowTitle, id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        // A plain Window (not the Settings scene): on macOS 26 the Settings scene
        // always renders an unremovable "<App name> Settings" centred title. A
        // regular window hosting PreferencesView's NavigationSplitView gets the
        // Xcode-Settings look — traffic lights inside the sidebar's glass card.
        // The title is blank: the detail column draws its own pane title in a
        // material inset bar, so a window title would just double it.
        Window(Text(verbatim: ""), id: "preferences") {
            PreferencesView()
                .environment(profileStore)
                .environment(mappingStore)
                .environment(faviconStore)
                .environment(geoipStore)
                .environment(torrentStore)
                .environment(tagColorStore)
        }
        // Compact: the toolbar row collapses to a slim lights-only strip (the
        // title is blank and there are no items), instead of a tall empty bar
        // above the pane title.
        .windowToolbarStyle(.unifiedCompact)
        .defaultSize(width: 880, height: 580)
    }
}

// MARK: - File commands

private struct FileCommands: Commands {
    let torrentStore: TorrentStore

    var body: some Commands {
        CommandGroup(before: .newItem) {
            Button(.App.menuFileAddTorrent) {
                torrentStore.openAddSheet()
            }
            .keyboardShortcut("o", modifiers: .command)

            Button(.App.menuFileAddLink) {
                torrentStore.openAddSheet(mode: .link)
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
        }
    }
}

// MARK: - Edit commands

/// Find focuses the main window's search field through the store's UI state;
/// Copy Magnet Link is an explicit pasteboard command because ⌘C itself stays
/// with the focused responder (the table copies names, text fields copy text).
/// Neither reads a per-poll value, so refreshes do not rebuild the Edit menu.
private struct EditCommands: Commands {
    let torrentStore: TorrentStore

    var body: some Commands {
        CommandGroup(after: .pasteboard) {
            Button(.App.menuEditFind) {
                torrentStore.ui.focusSearch()
            }
            .keyboardShortcut("f", modifiers: .command)

            Divider()

            Button(.App.menuEditCopyMagnetLink) {
                torrentStore.copyMagnetLinks()
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(torrentStore.list.selectedTorrentIDs.isEmpty)
        }
    }
}

// MARK: - View commands

private struct ViewCommands: Commands {
    let torrentStore: TorrentStore
    @AppStorage(PreferenceKeys.sidebarVisible) private var sidebarVisible = true

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button(sidebarVisible ? .App.menuViewHideSidebar : .App.menuViewShowSidebar) {
                sidebarVisible.toggle()
            }
            .keyboardShortcut("s", modifiers: [.command, .control])

            Button(torrentStore.inspector.isVisible ? .App.menuViewHideInspector : .App.menuViewShowInspector) {
                torrentStore.inspector.isVisible.toggle()
            }
            .keyboardShortcut("i", modifiers: .command)
        }
    }
}

// MARK: - Torrent commands

/// Selection-based torrent actions and their keyboard shortcuts. Everything
/// reads the store's selection rather than the focused view, matching the
/// toolbar: a shortcut works wherever focus sits in the window.
private struct TorrentCommands: Commands {
    let torrentStore: TorrentStore

    private var ids: [Torrent.ID] { Array(torrentStore.list.selectedTorrentIDs) }
    private var canAct: Bool { torrentStore.actionsEnabled && !ids.isEmpty }
    private var canRename: Bool { canAct && ids.count == 1 }

    var body: some Commands {
        CommandMenu(.App.menuTorrentTitle) {
            Button(.App.menuTorrentResume) {
                torrentStore.perform(.resume, ids: ids)
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(!canAct || !torrentStore.list.selectionStartStop.canStart)

            Button(.App.menuTorrentPause) {
                torrentStore.perform(.pause, ids: ids)
            }
            .keyboardShortcut("p", modifiers: .command)
            .disabled(!canAct || !torrentStore.list.selectionStartStop.canStop)

            // Same submenu the row context menu shows. No checkmarks: reading a
            // torrent's live priority here would rebuild the menu bar on every
            // poll. Shortcuts follow the canonical high → normal → low order.
            Menu(.App.menuTorrentPriority) {
                Button(.App.menuTorrentPriorityHigh) {
                    torrentStore.perform(.setPriority(.high), ids: ids)
                }
                .keyboardShortcut("1", modifiers: [.command, .option])

                Button(.App.menuTorrentPriorityNormal) {
                    torrentStore.perform(.setPriority(.normal), ids: ids)
                }
                .keyboardShortcut("2", modifiers: [.command, .option])

                Button(.App.menuTorrentPriorityLow) {
                    torrentStore.perform(.setPriority(.low), ids: ids)
                }
                .keyboardShortcut("3", modifiers: [.command, .option])
            }
            .disabled(!canAct)

            Button(.App.menuTorrentToggleSelected) {
                toggle(ids)
            }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!canAct)

            Button(.App.menuTorrentToggleAll) {
                toggle(torrentStore.list.torrents.map(\.id))
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(!torrentStore.actionsEnabled)

            Divider()

            Button(.App.menuTorrentVerify) {
                torrentStore.perform(.verify, ids: ids)
            }
            .disabled(!canAct)

            Button(.App.menuTorrentReannounce) {
                torrentStore.perform(.reannounce, ids: ids)
            }
            .disabled(!canAct)

            Divider()

            Button(.App.menuTorrentEditLabels) {
                torrentStore.perform(.editLabels, ids: ids)
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])
            .disabled(!canAct || !torrentStore.session.supportsLabels)

            Button(.App.menuTorrentSetLocation) {
                torrentStore.perform(.setLocation, ids: ids)
            }
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .disabled(!canAct)

            Button(.App.menuTorrentRename) {
                torrentStore.perform(.rename, ids: ids)
            }
            // F2 is the AppKit function-key scalar (NSF2FunctionKey); SwiftUI
            // has no named constant for function keys.
            .keyboardShortcut("\u{F705}", modifiers: [])
            .disabled(!canRename)

            Divider()

            Button(.App.menuTorrentRemove) {
                torrentStore.perform(.remove, ids: ids)
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(!canAct)

            Button(.App.menuTorrentRemoveAndDeleteData) {
                torrentStore.perform(.removeAndDeleteData, ids: ids)
            }
            .keyboardShortcut(.delete, modifiers: [.command, .option])
            .disabled(!canAct)
        }
    }

    private func toggle(_ ids: [Torrent.ID]) {
        let targets = torrentToggleTargets(ids: ids, torrents: torrentStore.list.torrents)
        Task {
            if !targets.stop.isEmpty { await torrentStore.actions.stop(targets.stop) }
            if !targets.start.isEmpty { await torrentStore.actions.start(targets.start) }
        }
    }
}

/// Per-torrent start/stop split, matching transgui's toggle: a stopped torrent
/// starts, anything else stops. `torrents` order is kept and unknown ids are
/// ignored.
nonisolated func torrentToggleTargets(
    ids: [Torrent.ID], torrents: [Torrent]
) -> (start: [Torrent.ID], stop: [Torrent.ID]) {
    let selected = Set(ids)
    var start: [Torrent.ID] = []
    var stop: [Torrent.ID] = []
    for torrent in torrents where selected.contains(torrent.id) {
        if torrent.isStopped {
            start.append(torrent.id)
        } else {
            stop.append(torrent.id)
        }
    }
    return (start, stop)
}

extension TorrentStore {
    /// Copies the selected torrents' magnet links, one per line, in the same
    /// filtered and sorted order the table shows.
    func copyMagnetLinks() {
        guard
            let text = selectedMagnetLinksText(
                from: list.visibleTorrents, ids: list.selectedTorrentIDs)
        else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}

/// Clipboard text for ⇧⌘C. Split out so the displayed-row source and ordering
/// are testable without a window or the pasteboard.
nonisolated func selectedMagnetLinksText(
    from torrents: [Torrent], ids: Set<Torrent.ID>
) -> String? {
    let links = torrents.filter { ids.contains($0.id) }.map(\.magnetURI)
    return links.isEmpty ? nil : links.joined(separator: "\n")
}

// MARK: - About commands

private struct AboutCommands: Commands {
    let updateService: UpdateService
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(.App.menuAppAbout) {
                openWindow(id: "about")
            }
            Button(.App.menuAppCheckForUpdates) {
                updateService.checkForUpdates(nil)
            }
        }
    }
}

// MARK: - Preferences commands

/// The Preferences window lives in a plain `Window` scene (so we can hide the
/// title bar), so we re-add the app-menu Settings item manually.
private struct PreferencesCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button(.App.menuAppPreferences) {
                openWindow(id: "preferences")
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}

// MARK: - Help commands

/// Opens the GitHub bug-report form with the app and daemon versions
/// pre-filled where known. Shared by the Help menu item and the status-bar
/// ladybug button — both read through this one URL builder.
enum BugReport {
    static var appVersion: String? {
        let info = Bundle.main.infoDictionary
        let short = (info?["CFBundleShortVersionString"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let build = (info?["CFBundleVersion"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        if let short, let build {
            return "\(short) (\(build))"
        }
        return short ?? build
    }

    static func url(daemonVersion: String?) -> URL? {
        var components = URLComponents(
            string: "https://github.com/jvacek/TransmissionSwift/issues/new")
        var items = [URLQueryItem(name: "template", value: "bug_report.yml")]
        if let appVersion {
            items.append(URLQueryItem(name: "app-version", value: appVersion))
        }
        if let daemonVersion, !daemonVersion.isEmpty {
            items.append(URLQueryItem(name: "daemon-version", value: daemonVersion))
        }
        items.append(URLQueryItem(name: "macos-version", value: macOSVersion))
        components?.queryItems = items
        return components?.url
    }

    private static var macOSVersion: String {
        ProcessInfo.processInfo.operatingSystemVersionString
    }
}

private struct HelpCommands: Commands {
    let torrentStore: TorrentStore
    @Environment(\.openURL) private var openURL

    var body: some Commands {
        CommandGroup(after: .help) {
            Button(.App.menuHelpReportBug) {
                if let url = BugReport.url(daemonVersion: torrentStore.session.daemonVersion) {
                    openURL(url)
                }
            }
            .accessibilityIdentifier("help.reportBug")
        }
    }
}

// MARK: - Server commands

private struct ServerCommands: Commands {
    let profileStore: ServerProfileStore
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu(.App.menuServerTitle) {
            if profileStore.profiles.isEmpty {
                Text(.App.menuServerNoServers)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(profileStore.profiles.enumerated()), id: \.element.id) {
                    index, profile in
                    Toggle(
                        isOn: Binding(
                            get: { profileStore.activeProfile?.id == profile.id },
                            set: { on in if on { try? profileStore.setActive(profile.id) } }
                        )
                    ) {
                        Text(profile.label)
                    }
                    .keyboardShortcut(
                        index < 9
                            ? KeyEquivalent(Character(String(index + 1))) : KeyEquivalent("0"),
                        modifiers: .command
                    )
                }
            }
            Divider()
            Button(.App.menuServerServerSettings) {
                UserDefaults.standard.set(PrefsTab.servers.rawValue, forKey: PreferenceKeys.prefsPendingNavTab)
                openWindow(id: "preferences")
            }
        }
    }
}
