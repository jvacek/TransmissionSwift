// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
import TransmissionCore
import UniformTypeIdentifiers

/// Adds a `.torrent` file to a server, with the options the daemon's
/// `torrent-add` accepts.
struct AddTorrentFileIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "addTorrentFile.title", defaultValue: "Add Torrent File", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "addTorrentFile.description", defaultValue: "Adds a .torrent file to a Transmission server.",
                table: "Intents"))
    }
    static let openAppWhenRun = false

    /// `.data` because App Intents' metadata processor can't resolve the app's
    /// imported `org.bittorrent.torrent` UTI; the daemon rejects non-torrent
    /// payloads anyway.
    @Parameter(
        title: LocalizedStringResource(
            "addTorrentFile.torrentFile.parameter", defaultValue: "Torrent File", table: "Intents"),
        supportedContentTypes: [.data])
    var file: IntentFile

    @Parameter(
        title: LocalizedStringResource("addTorrentFile.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("addTorrentFile.paused.parameter", defaultValue: "Add Paused", table: "Intents"))
    var paused: Bool?

    @Parameter(
        title: LocalizedStringResource(
            "addTorrentFile.destination.parameter", defaultValue: "Destination Folder", table: "Intents"))
    var destination: String?

    @Parameter(
        title: LocalizedStringResource("addTorrentFile.labels.parameter", defaultValue: "Labels", table: "Intents"))
    var labels: [String]?

    @Parameter(
        title: LocalizedStringResource("addTorrentFile.priority.parameter", defaultValue: "Priority", table: "Intents"),
        default: .normal)
    var priority: PriorityOption?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dialog = try await addTorrent(
            server: server, link: nil, file: file, paused: paused,
            destination: destination, labels: labels, priority: priority)
        return .result(dialog: IntentDialog(stringLiteral: dialog))
    }
}

/// Adds a magnet link or torrent URL to a server. Separate from
/// `AddTorrentFileIntent` because a link and a file are mutually exclusive, and
/// App Intents can't express "exactly one of these two".
struct AddMagnetLinkIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource(
        "addTorrentLink.title", defaultValue: "Add Torrent Link", table: "Intents")
    static var description: IntentDescription? {
        IntentDescription(
            LocalizedStringResource(
                "addTorrentLink.description",
                defaultValue: "Adds a magnet link or torrent URL to a Transmission server.", table: "Intents"))
    }
    static let openAppWhenRun = false

    /// Kept named `magnet` so parameter identifiers in existing Shortcuts stay
    /// valid; the title also accepts an http(s) URL.
    @Parameter(
        title: LocalizedStringResource(
            "addTorrentLink.link.parameter", defaultValue: "Magnet Link or URL", table: "Intents"))
    var magnet: URL

    @Parameter(
        title: LocalizedStringResource("addTorrentLink.server.parameter", defaultValue: "Server", table: "Intents"))
    var server: ServerEntity?

    @Parameter(
        title: LocalizedStringResource("addTorrentLink.paused.parameter", defaultValue: "Add Paused", table: "Intents"))
    var paused: Bool?

    @Parameter(
        title: LocalizedStringResource(
            "addTorrentLink.destination.parameter", defaultValue: "Destination Folder", table: "Intents"))
    var destination: String?

    @Parameter(
        title: LocalizedStringResource("addTorrentLink.labels.parameter", defaultValue: "Labels", table: "Intents"))
    var labels: [String]?

    @Parameter(
        title: LocalizedStringResource("addTorrentLink.priority.parameter", defaultValue: "Priority", table: "Intents"),
        default: .normal)
    var priority: PriorityOption?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dialog = try await addTorrent(
            server: server, link: magnet.absoluteString, file: nil, paused: paused,
            destination: destination, labels: labels, priority: priority)
        return .result(dialog: IntentDialog(stringLiteral: dialog))
    }
}

/// Shared add path. A file payload is spooled into a unique temp directory so a
/// crafted `filename` can't escape it, and removed when the call returns.
private func addTorrent(
    server: ServerEntity?,
    link: String?,
    file: IntentFile?,
    paused: Bool?,
    destination: String?,
    labels: [String]?,
    priority: PriorityOption?
) async throws -> String {
    let environment = try AppEnvironment.require()
    let (profile, service) = try environment.requireService(server)
    let mutations = try environment.requireMutations(service)

    var stagedDirectory: URL?
    defer { if let stagedDirectory { try? FileManager.default.removeItem(at: stagedDirectory) } }

    let linkURL: String?
    let fileURL: URL?
    let source: AddedSource
    if let link {
        linkURL = link
        fileURL = nil
        source = link.hasPrefix("magnet:") ? .magnetLink : .torrentURL
    } else if let file {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TransmissionSwift-Intent-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        stagedDirectory = directory
        let name = (file.filename as NSString).lastPathComponent
        let url = directory.appendingPathComponent(name.isEmpty ? "upload.torrent" : name)
        try file.data.write(to: url, options: .atomic)
        linkURL = nil
        fileURL = url
        source = .file(name: name.isEmpty ? nil : name)
    } else {
        throw IntentError(message: String(localized: .Intents.addTorrentErrorNoSource))
    }

    let startWhenAdded = !(paused ?? false)
    do {
        try await mutations.add(
            fileURL: fileURL,
            linkURL: linkURL,
            destination: destination ?? "",
            labels: labels ?? [],
            priority: (priority ?? .normal).domain,
            startWhenAdded: startWhenAdded,
            files: [])
    } catch {
        throw IntentError(message: error.localizedDescription)
    }

    return source.dialog(server: profile.label, paused: !startWhenAdded)
}

private enum AddedSource {
    case magnetLink
    case torrentURL
    case file(name: String?)

    /// One whole sentence per case, so translations can reorder freely.
    func dialog(server: String, paused: Bool) -> String {
        switch (self, paused) {
        case (.magnetLink, false): String(localized: .Intents.addTorrentResultMagnetLink(server: server))
        case (.magnetLink, true): String(localized: .Intents.addTorrentResultMagnetLinkPaused(server: server))
        case (.torrentURL, false): String(localized: .Intents.addTorrentResultTorrentURL(server: server))
        case (.torrentURL, true): String(localized: .Intents.addTorrentResultTorrentURLPaused(server: server))
        case (.file(let name?), false):
            String(localized: .Intents.addTorrentResultNamedFile(name: name, server: server))
        case (.file(let name?), true):
            String(localized: .Intents.addTorrentResultNamedFilePaused(name: name, server: server))
        case (.file(nil), false): String(localized: .Intents.addTorrentResultFile(server: server))
        case (.file(nil), true): String(localized: .Intents.addTorrentResultFilePaused(server: server))
        }
    }
}
