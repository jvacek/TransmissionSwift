// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore

/// The status buckets a shortcut can filter torrents by — the same set as the
/// app's sidebar (`TorrentStatusFilter`), plus `All` to clear the filter. Kept
/// in the app target so `TransmissionCore` stays AppIntents-free.
enum TorrentStatusOption: String, AppEnum, CaseIterable, Sendable {
    case all
    case downloading
    case seeding
    case active
    case paused
    case checking
    case queued
    case error

    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("torrentStatus.typeName", defaultValue: "Torrent Status", table: "Intents"))
    static let caseDisplayRepresentations: [TorrentStatusOption: DisplayRepresentation] = [
        .all: DisplayRepresentation(
            title: LocalizedStringResource("torrentStatus.all", defaultValue: "All", table: "Intents")),
        .downloading: DisplayRepresentation(
            title: LocalizedStringResource("torrentStatus.downloading", defaultValue: "Downloading", table: "Intents")),
        .seeding: DisplayRepresentation(
            title: LocalizedStringResource("torrentStatus.seeding", defaultValue: "Seeding", table: "Intents")),
        .active: DisplayRepresentation(
            title: LocalizedStringResource("torrentStatus.active", defaultValue: "Active", table: "Intents")),
        .paused: DisplayRepresentation(
            title: LocalizedStringResource("torrentStatus.paused", defaultValue: "Paused", table: "Intents")),
        .checking: DisplayRepresentation(
            title: LocalizedStringResource("torrentStatus.checking", defaultValue: "Checking", table: "Intents")),
        .queued: DisplayRepresentation(
            title: LocalizedStringResource("torrentStatus.queued", defaultValue: "Queued", table: "Intents")),
        .error: DisplayRepresentation(
            title: LocalizedStringResource("torrentStatus.error", defaultValue: "Error", table: "Intents")),
    ]

    var filter: TorrentStatusFilter {
        switch self {
        case .all: .all
        case .downloading: .downloading
        case .seeding: .seeding
        case .active: .active
        case .paused: .paused
        case .checking: .checking
        case .queued: .queued
        case .error: .error
        }
    }
}

/// Returns a server's torrents as entities, so a shortcut can choose one or
/// loop over them. Also donates the result to Spotlight.
struct GetTorrentsIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "getTorrents.title", defaultValue: "Get Torrents", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "getTorrents.description",
                defaultValue:
                    "Returns torrents from a Transmission server. Filters combine, so a torrent must match every one you set. Blank filters are ignored.",
                table: "Intents")
        )
    }
    static let openAppWhenRun = false

    @Parameter(title: LocalizedStringResource("getTorrents.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("getTorrents.status.parameter", defaultValue: "Status", table: "Intents"),
        description: LocalizedStringResource(
            "getTorrents.status.parameterDescription", defaultValue: "Only torrents in this state. Defaults to All.",
            table: "Intents"),
        default: .all)
    var status: TorrentStatusOption?

    @Parameter(
        title: LocalizedStringResource("getTorrents.label.parameter", defaultValue: "Label", table: "Intents"),
        description: LocalizedStringResource(
            "getTorrents.label.parameterDescription", defaultValue: "Only torrents carrying this label.",
            table: "Intents"))
    var label: String?

    @Parameter(
        title: LocalizedStringResource("getTorrents.tracker.parameter", defaultValue: "Tracker", table: "Intents"),
        description: LocalizedStringResource(
            "getTorrents.tracker.parameterDescription",
            defaultValue: "Only torrents whose primary tracker is this host.", table: "Intents"))
    var tracker: String?

    @Parameter(
        title: LocalizedStringResource("getTorrents.search.parameter", defaultValue: "Search", table: "Intents"),
        description: LocalizedStringResource(
            "getTorrents.search.parameterDescription", defaultValue: "Only torrents whose name contains this text.",
            table: "Intents"))
    var search: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Get torrents on \(\.$server)") {
            \.$status
            \.$label
            \.$tracker
            \.$search
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<[TorrentEntity]> & ProvidesDialog {
        let environment = try AppEnvironment.require()
        let (profile, service) = try environment.requireService(server)

        var selection = TorrentFilterSelection()
        if let status {
            selection.setStatus(status.filter)
        }
        if let label {
            selection.labels = [label]
        }
        if let tracker {
            selection.trackers = [tracker]
        }
        let catalog = try await TorrentCatalog.torrents(profile: profile, service: service)
        let torrents =
            catalog
            .filtered(by: selection)
            .searched(search ?? "")

        let serverID = profile.id.uuidString
        // Donate the full catalogue, not the filtered result: pruning treats
        // anything absent from the donation as removed, so a filtered shortcut
        // would unindex every torrent it did not return.
        let catalogEntities = catalog.map { TorrentEntity(torrent: $0, serverID: serverID) }
        await SpotlightIndexer.indexTorrents(catalogEntities, serverID: serverID)
        let entities = torrents.map { TorrentEntity(torrent: $0, serverID: serverID) }
        guard !entities.isEmpty else {
            return .result(
                value: entities, dialog: IntentDialog(.Intents.getTorrentsResultEmpty(server: profile.label)))
        }
        let dialog = IntentDialog(
            stringLiteral: String(
                localized: .Intents.getTorrentsResultCount(count: entities.count, server: profile.label)))
        return .result(value: entities, dialog: dialog)
    }
}
