// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import TransmissionRPC

/// Surfaced to the UI when a user-initiated action fails. Identifiable so it
/// can drive SwiftUI `.alert(item:)` directly. The app supplies the title and
/// message.
public enum ActionError: Error, Identifiable, Sendable {
    /// An app-side failure with its message already localised.
    case failed(message: String)
    /// Any other thrown error; the app renders its `localizedDescription`.
    case underlying(any Error)
    /// No daemon is connected.
    case notConnected
    /// The torrent left the list before the action ran.
    case torrentNotInList
    /// The connected server couldn't report whether its peer port is open.
    case portStatusUnavailable
    /// The torrent was already present on the daemon. The associated value is
    /// the torrent's name, for use in the alert message.
    case torrentDuplicate(name: String)

    public var id: String { String(describing: self) }

    /// Map any thrown error to the alert to show.
    public static func from(_ error: any Error) -> ActionError {
        if let actionError = error as? ActionError { return actionError }
        if case .torrentDuplicate(let name) = error as? TransmissionError {
            return .torrentDuplicate(name: name)
        }
        return .underlying(error)
    }
}

/// A removal awaiting user confirmation. Identifiable so it can drive
/// SwiftUI `.confirmationDialog(item:)` directly.
public struct PendingRemoval: Identifiable, Sendable {
    public let id = UUID()
    public let ids: [Torrent.ID]
    public let deleteLocalData: Bool
}

/// The single source of truth the UI binds to. Wraps a read-only
/// `TorrentReading` (plus an optional `TorrentMutating`), owns the connection
/// state machine and the poll loop, and coordinates the focused collaborator
/// models.
///
/// Views read this from the environment and reach the collaborators through it
/// (e.g. `store.list.visibleTorrents`, `store.session.freeSpace`,
/// `store.actions.start(_:)`).
@MainActor
@Observable
public final class TorrentStore {
    /// The torrent list and everything derived from it: rows, facets,
    /// selection, search, filters, sort.
    public let list: TorrentListModel
    /// The connected daemon's session-level state and reads/writes.
    public let session = SessionModel()
    /// The inspector pane's detail, visibility and tab.
    public let inspector: InspectorModel
    /// Every torrent mutation, plus the staged remove confirmation.
    public let actions: TorrentActionModel
    /// Presentation state for the main window's sheets.
    public let ui = TorrentSheetState()

    public private(set) var connection: ConnectionState = .connecting
    /// Non-nil when a user action failed. Cleared by the view when the alert is dismissed.
    public var lastActionError: ActionError?

    /// True while the app has a live connection to a daemon. Gates any
    /// session-side setting that can only be read/changed when connected.
    public var isConnected: Bool {
        connection.isConnected
    }

    /// True when the backing service supports mutation actions.
    public private(set) var actionsEnabled: Bool = true
    /// True while the poll loop is retrying a transient failure. The connection
    /// stays `.connected` so stale data and session settings remain usable; this
    /// flag drives the "reconnecting" indicator.
    public private(set) var isReconnecting = false

    private var service: any TorrentReading
    private var streamTask: Task<Void, Never>?
    private var freeSpaceTask: Task<Void, Never>?
    private var healthTask: Task<Void, Never>?
    /// Bumped whenever a stream is replaced, so a cancelled task that is still
    /// finishing a tick cannot write into the new session's state.
    private var streamGeneration = 0
    /// Kept here as well as in the service, so a server switched to while the
    /// window is hidden starts at the same pace.
    private var isPollingReduced = false

    public init(
        service: any TorrentReading,
        inspectorDefaults: UserDefaults = .standard,
        tablePreferences: any TablePreferencesStoring = UserDefaultsTablePreferencesStore()
    ) {
        let list = TorrentListModel(preferences: tablePreferences)
        self.list = list
        let inspector = InspectorModel(list: list, defaults: inspectorDefaults)
        self.inspector = inspector
        self.actions = TorrentActionModel(list: list, inspector: inspector)
        self.service = service
        let mutations = service.mutations
        self.actionsEnabled = mutations != nil
        session.connect(reading: service, mutations: mutations)
        session.onError = { [weak self] in self?.lastActionError = $0 }
        actions.connect(mutations: mutations)
        actions.onError = { [weak self] in self?.lastActionError = $0 }
        inspector.connect(reading: service)
        startStream()
    }

    /// Suspend polling while the app is in the background. Cancels the stream
    /// and free-space tasks without changing the connection state.
    public func pausePolling() {
        stopPolling()
    }

    /// Resume polling after returning to the foreground. Restarts the stream
    /// from scratch, which also re-fetches free space and alt-speed state.
    ///
    /// No-op unless a stream was already live (`.connecting`/`.connected`). From
    /// `.disconnected` or `.awaitingKeychain` a restart would drive the no-server
    /// placeholder service back to `.connected`, masking the failure. Recovering
    /// from those states is `ConnectionCoordinator`'s job, via the Reconnect button.
    public func resumePolling() {
        guard connection == .connecting || connection.isConnected else { return }
        startStream()
    }

    /// Poll at the full-list interval only, for while the window is hidden.
    /// Unlike `pausePolling` the Dock badge keeps up. Leaving it refreshes at once.
    public func setReducedPolling(_ reduced: Bool) async {
        isPollingReduced = reduced
        await (service as? any PollPacing)?.setReducedPolling(reduced)
    }

    /// Swap the backing service and restart the poll stream. Used when the
    /// active server profile changes at runtime (first-run or server switching).
    public func connect(service: any TorrentReading) {
        stopPolling()
        install(service)
        connection = .connecting
        startStream()
    }

    /// Stop polling and forget the current daemon. Used when no server profile
    /// remains, so the app does not keep talking to a removed server.
    public func disconnect(reason: String) {
        stopPolling()
        streamGeneration += 1
        install(EmptyTorrentService())
        connection = .disconnected(reason: reason)
    }

    private func stopPolling() {
        streamTask?.cancel()
        freeSpaceTask?.cancel()
        stopHealth()
    }

    private func stopHealth() {
        healthTask?.cancel()
        healthTask = nil
        isReconnecting = false
    }

    /// Point every sub-model at a new daemon and drop the previous one's state.
    private func install(_ service: any TorrentReading) {
        self.service = service
        let mutations = service.mutations
        actionsEnabled = mutations != nil
        session.connect(reading: service, mutations: mutations)
        session.reset()
        actions.connect(mutations: mutations)
        inspector.connect(reading: service)
        resetPerServerState()
        list.setDownloadDirectory(nil)
        list.setTorrents([])
        // Sidebar filters are per-server state — a tracker/folder/label filter
        // from server A would otherwise show "0 torrents" against server B's
        // (different) tracker set until the user re-picks one.
        list.resetFilters()
    }

    /// UI state scoped to one daemon. Torrent ids are only unique per server,
    /// so a selection, search, or staged dialog must not survive into another
    /// daemon. Reconnect (`resumePolling`) deliberately keeps them; this runs
    /// on a real session boundary only.
    private func resetPerServerState() {
        list.selectedTorrentIDs.removeAll()
        list.searchQuery = ""
        actions.pendingRemoval = nil
        ui.editLabelsTargetIDs = []
        ui.showEditLabels = false
        ui.setLocationTargetIDs = []
        ui.showSetLocation = false
        ui.renameTorrentTargetID = nil
        ui.showRenameTorrent = false
        lastActionError = nil
    }

    private func startStream() {
        // Capture the service now so a cancelled task can't accidentally call
        // methods on whatever service connect() installs while it's running.
        streamGeneration += 1
        stopHealth()
        let generation = streamGeneration
        let capturedService = service
        streamTask = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled else { return }
            // Subscribe before the poll loop starts so the first failure is not
            // lost. Services without the capability simply have no indicator.
            if let reporter = capturedService as? any PollHealthReporting {
                let health = await reporter.pollHealth()
                guard !Task.isCancelled else { return }
                self.healthTask = Task { @MainActor [weak self] in
                    for await state in health {
                        guard let self, generation == self.streamGeneration else { return }
                        self.isReconnecting = state == .failing
                    }
                }
            }
            await (capturedService as? any PollPacing)?.setReducedPolling(self.isPollingReduced)
            let stream = await capturedService.torrentsStream()
            guard !Task.isCancelled else { return }
            // freeSpace() also warms the session cache in RPCTorrentService;
            // `session.load` runs it first, so the cache-backed reads after it
            // see warm values.
            await self.session.load(from: capturedService)
            guard generation == self.streamGeneration, !Task.isCancelled else { return }
            self.list.setDownloadDirectory(await capturedService.downloadDirectory())
            guard generation == self.streamGeneration, !Task.isCancelled else { return }
            self.startFreeSpacePoll()
            do {
                for try await snapshot in stream {
                    guard generation == self.streamGeneration else { return }
                    self.list.setTorrents(snapshot)
                    // The list snapshot carries no files/peers; the inspector
                    // fetches its own detail on the same cadence. Fire-and-forget
                    // so a slow detail request can't stretch the list interval.
                    Task { await self.inspector.poll() }
                    // Only write once: a poll tick must not churn observers.
                    if self.connection != .connected {
                        self.connection = .connected
                    }
                }
            } catch {
                guard !Task.isCancelled, generation == self.streamGeneration else { return }
                self.stopHealth()
                self.connection = .disconnected(reason: error.localizedDescription)
            }
        }
    }

    private func startFreeSpacePoll() {
        freeSpaceTask?.cancel()
        let generation = streamGeneration
        let capturedService = service
        freeSpaceTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                let v = UserDefaults.standard.double(forKey: PreferenceKeys.freeSpaceIntervalSeconds)
                let interval = v > 0 ? v : PollingIntervals.defaultFreeSpace
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled, generation == self.streamGeneration else { break }
                await self.session.poll(from: capturedService)
            }
        }
    }

    // MARK: - Sheet entry points

    public func openAddSheet(mode: AddTorrentInputMode = .file, prefilledURL: URL? = nil) {
        ui.addTorrentStartMode = mode
        ui.addTorrentPrefilledURL = prefilledURL
        ui.showAddTorrent = true
    }

    /// Entry point for adds that already carry a payload (dropped file, magnet
    /// link, torrent URL, "Open With"). Honours the "Show dialog before adding"
    /// app pref: with the dialog on (the default) the sheet opens prefilled;
    /// with it off the torrent is added immediately with the sheet's defaults
    /// (daemon's default folder, no labels, normal priority, start on).
    /// `showDialog` defaults to the app pref so tests can inject it directly.
    public func addFromExternalURL(
        _ url: URL, showDialog: Bool = UserDefaults.standard.bool(forKey: PreferenceKeys.showAddDialogBeforeAdding)
    ) {
        guard actionsEnabled else { return }
        let mode: AddTorrentInputMode
        switch url.scheme?.lowercased() {
        case "magnet", "http", "https": mode = .link
        default:
            guard url.isFileURL else { return }
            mode = .file
        }
        guard showDialog else {
            let deleteAfterAdding = UserDefaults.standard.bool(
                forKey: PreferenceKeys.deleteTorrentFileAfterAdding)
            Task {
                await actions.reportingFailure {
                    try await actions.add(
                        fileURL: mode == .file ? url : nil,
                        linkURL: mode == .file ? nil : url.absoluteString,
                        destination: "", labels: [], priority: .normal,
                        startWhenAdded: true, deleteFileAfterAdding: deleteAfterAdding)
                }
            }
            return
        }
        openAddSheet(mode: mode, prefilledURL: url)
    }

    public func openEditLabels(for ids: [Torrent.ID]) {
        guard actionsEnabled, session.supportsLabels, !ids.isEmpty else { return }
        ui.editLabelsTargetIDs = ids
        ui.showEditLabels = true
    }

    public func openSetLocation(for ids: [Torrent.ID]) {
        guard actionsEnabled, !ids.isEmpty else { return }
        ui.setLocationTargetIDs = ids
        ui.showSetLocation = true
    }

    public func openRenameTorrent(for id: Torrent.ID) {
        guard actionsEnabled else { return }
        ui.renameTorrentTargetID = id
        ui.showRenameTorrent = true
    }

    // MARK: - Service reads

    /// The torrent to resolve a mapping against. From the torrent list the
    /// `files` array isn't fetched, so fetch inspector detail on demand when
    /// `{file}` needs to tell a single-file torrent (open the file) from a
    /// multi-file one (open the folder). Falls back to the list torrent when
    /// the fetch fails or files are already known.
    public func torrentForOpening(_ torrent: Torrent) async -> Torrent {
        if !torrent.files.isEmpty { return torrent }
        return (try? await service.inspectorData(for: torrent.id)) ?? torrent
    }

    /// Capture an anonymised snapshot of the current daemon state and write it
    /// to `url`. Runs the full pipeline: raw capture → scope (current filters
    /// + torrent limit) → deterministic redaction → leak check → write.
    /// Returns what was redacted and how many torrents made it in, for the
    /// capture-complete alert. `tagColors` (the local tag→colour assignments)
    /// is embedded so replay shows the same colours; it's dropped when the
    /// capture anonymises names, since fuzzed labels wouldn't match them.
    public func captureSnapshot(
        to url: URL,
        options: SnapshotRedactionOptions = SnapshotRedactionOptions(),
        tagColors: [String: TagColor] = [:]
    ) async throws -> SnapshotCaptureResult {
        let visibleOrder = options.respectFilters ? list.visibleTorrents.map(\.id) : nil
        let requestedIDs = SnapshotScope.requestIDs(
            visibleOrder: visibleOrder, maxTorrents: options.maxTorrents)
        let raw = try await service.captureRawSnapshot(ids: requestedIDs)
        let scoped = SnapshotScope.apply(
            to: raw.torrents, visibleOrder: visibleOrder, maxTorrents: options.maxTorrents
        )
        var scopedRaw = raw
        scopedRaw.torrents = scoped
        scopedRaw.tagColors = options.includeNames ? (tagColors.isEmpty ? nil : tagColors) : nil
        let redactor = SnapshotRedactor(options: options)
        let (tree, summary) = try redactor.redact(scopedRaw)
        try SnapshotLeakChecker.check(
            tree,
            namesKept: options.includeNames,
            anonymizeTrackers: options.anonymizeTrackers
        )
        let data = try JSONSerialization.data(
            withJSONObject: tree,
            options: [.sortedKeys, .prettyPrinted]
        )
        try data.write(to: url, options: .atomic)
        return SnapshotCaptureResult(summary: summary, torrentCount: scoped.count)
    }

    // MARK: - Connection state

    public func setConnectionFailed(reason: String) {
        connection = .disconnected(reason: reason)
    }

    /// Cancel any in-flight stream and mark the connection as waiting for
    /// keychain access. Called before the blocking macOS keychain dialog so
    /// the existing mock stream can't race back and overwrite the state.
    public func beginKeychainWait() {
        stopPolling()
        connection = .awaitingKeychain
        list.setTorrents([])
        session.reset()
    }

    /// Override the connection state — used by the debug menu (slice 6).
    public func simulateConnection(_ state: ConnectionState) {
        connection = state
    }
}
