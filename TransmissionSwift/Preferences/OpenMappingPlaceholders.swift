// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore

/// The template placeholder catalogue and preset templates, shared by the
/// sheet's insert menu, its reference popover and its preset menu. Kept in
/// one place so the two placeholder surfaces cannot drift apart.
enum OpenMappingPlaceholders {
    /// The template tokens users type. Interpolated into the help copy so the
    /// token itself stays data and only the words are translatable.
    enum Token {
        static let file = "{file}"
        static let fileAbsolute = "{fileAbsolute}"
        static let host = "{host}"
        static let passwordEncoded = "{password-encoded}"
    }

    /// Single source of truth for the template placeholders: drives both the
    /// "Insert placeholder" menu and the reference popover, so the two can't
    /// drift apart.
    static let groups: [PlaceholderGroup] = [
        PlaceholderGroup(
            title: "File",
            items: [
                PlaceholderItem(
                    token: Token.file,
                    summary:
                        "The file or folder being opened, relative to the folder the torrent is saved under."
                ),
                PlaceholderItem(
                    token: Token.fileAbsolute,
                    summary:
                        "Same as \(Token.file), but prefixed with the torrent's full download folder (absolute path)."
                ),
            ]
        ),
        PlaceholderGroup(
            title: "Torrent",
            items: [
                PlaceholderItem(
                    token: "{folder}",
                    summary:
                        "The folder the torrent is saved under, relative to the daemon's default download folder."
                ),
                PlaceholderItem(token: "{path}", summary: "The torrent's full download folder."),
            ]
        ),
        PlaceholderGroup(
            title: "Server",
            items: [
                PlaceholderItem(token: Token.host, summary: "Server host."),
                PlaceholderItem(token: "{port}", summary: "Server port."),
                PlaceholderItem(token: "{user}", summary: "Server username (empty when unset)."),
                PlaceholderItem(
                    token: "{password}",
                    summary:
                        "Raw password. Avoid it when it can contain / or %. Prefer \(Token.passwordEncoded)."
                ),
                PlaceholderItem(
                    token: Token.passwordEncoded,
                    summary: "Percent-encoded password, safe to embed for basic auth."),
                PlaceholderItem(
                    token: "{download-dir}", summary: "The daemon's default download folder."),
            ]
        ),
    ]

    static let presets: [MappingPreset] = [
        MappingPreset(
            label: "Reveal in Finder (from local daemon)",
            defaultName: "Finder",
            template: "file:///{download-dir}/{folder}/{file}",
            action: .finder,
            explanation: "Reveal the torrent's file or folder in Finder. The daemon runs on this Mac."
        ),
        MappingPreset(
            label: "Reveal in Finder (mounted volume)",
            defaultName: "Finder",
            template: "file:///Volumes/transmission/{folder}/{file}",
            action: .finder,
            explanation: "Reveal the file or folder in Finder. The daemon's download folder is mounted on this Mac."
        ),
        MappingPreset(
            label: "Open with default app",
            defaultName: String(localized: "Default app"),
            template: "file:///{fileAbsolute}",
            action: .open,
            explanation: "Open the file with its default macOS app (e.g. Music for mp3, TextEdit for txt)."
        ),
        MappingPreset(
            label: "Open in Cyberduck",
            defaultName: "Cyberduck",
            template: "sftp://{user}@{host}/{fileAbsolute}",
            action: .open,
            explanation: "Open the file or download folder over SFTP in Cyberduck."
        ),
        MappingPreset(
            label: "Open in Swizzin web",
            defaultName: "Swizzin Web",
            template: "https://{user}:{password-encoded}@{host}/transmission.downloads/{folder}/{file}",
            action: .open,
            explanation: "Open the file in swizzin's web downloads view (basic auth)."
        ),
    ]
}

/// A ready-made template offered from the editor's Presets menu.
struct MappingPreset {
    let label: LocalizedStringResource
    let defaultName: String
    let template: String
    let action: OpenMappingAction
    let explanation: LocalizedStringResource
}

/// One selectable template placeholder with its one-line documentation.
struct PlaceholderItem: Identifiable {
    let token: String
    let summary: LocalizedStringResource
    var id: String { token }
}

/// A group of placeholders shown together in the insert menu and reference.
struct PlaceholderGroup: Identifiable {
    let title: LocalizedStringResource
    let items: [PlaceholderItem]
    var id: String { title.key }
}

/// Compact, scrollable reference for the template placeholders, shown from a
/// popover so it doesn't consume the sheet's limited vertical space.
struct PlaceholderReferenceView: View {
    let groups: [PlaceholderGroup]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(group.title)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        ForEach(group.items) { item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(verbatim: item.token)
                                    .font(.system(.caption, design: .monospaced))
                                    .frame(minWidth: 88, alignment: .leading)
                                Text(item.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    Text("How \(OpenMappingPlaceholders.Token.file) resolves")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Torrent list, single-file torrent: the file itself, e.g. \("myfile.txt")")
                    Text("Torrent list, multi-file torrent: the torrent's folder, e.g. \(("Series1/"))")
                    Text("Files tab, one file selected: that file, e.g. \(("Series1/Episode1"))")
                    Text(
                        "\(OpenMappingPlaceholders.Token.fileAbsolute) is the same path, prefixed with the torrent's download folder."
                    )
                }
                .font(.caption)
            }
            .padding(12)
        }
        .frame(width: 340, height: 380)
        .textSelection(.enabled)
    }
}
