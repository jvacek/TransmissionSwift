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
            title: .Preferences.mappingPlaceholdersFileGroup,
            items: [
                PlaceholderItem(
                    token: Token.file,
                    summary:
                        .Preferences.mappingPlaceholdersFileSummary
                ),
                PlaceholderItem(
                    token: Token.fileAbsolute,
                    summary:
                        .Preferences.mappingPlaceholdersFileAbsoluteSummary(token: Token.file)
                ),
            ]
        ),
        PlaceholderGroup(
            title: .Preferences.mappingPlaceholdersTorrentGroup,
            items: [
                PlaceholderItem(
                    token: "{folder}",
                    summary:
                        .Preferences.mappingPlaceholdersFolderSummary
                ),
                PlaceholderItem(token: "{path}", summary: .Preferences.mappingPlaceholdersPathSummary),
            ]
        ),
        PlaceholderGroup(
            title: .Preferences.mappingPlaceholdersServerGroup,
            items: [
                PlaceholderItem(token: Token.host, summary: .Preferences.mappingPlaceholdersHostSummary),
                PlaceholderItem(token: "{port}", summary: .Preferences.mappingPlaceholdersPortSummary),
                PlaceholderItem(token: "{user}", summary: .Preferences.mappingPlaceholdersUserSummary),
                PlaceholderItem(
                    token: "{password}",
                    summary:
                        .Preferences.mappingPlaceholdersPasswordSummary(token: Token.passwordEncoded)
                ),
                PlaceholderItem(
                    token: Token.passwordEncoded,
                    summary: .Preferences.mappingPlaceholdersPasswordEncodedSummary),
                PlaceholderItem(
                    token: "{download-dir}", summary: .Preferences.mappingPlaceholdersDownloadDirSummary),
            ]
        ),
    ]

    static let presets: [MappingPreset] = [
        MappingPreset(
            label: .Preferences.mappingPresetsFinderLocalLabel,
            defaultName: "Finder",
            template: "file:///{download-dir}/{folder}/{file}",
            action: .finder,
            explanation: .Preferences.mappingPresetsFinderLocalExplanation
        ),
        MappingPreset(
            label: .Preferences.mappingPresetsFinderMountedLabel,
            defaultName: "Finder",
            template: "file:///Volumes/transmission/{folder}/{file}",
            action: .finder,
            explanation: .Preferences.mappingPresetsFinderMountedExplanation
        ),
        MappingPreset(
            label: .Preferences.mappingPresetsDefaultAppLabel,
            defaultName: String(localized: .Preferences.mappingPresetsDefaultAppName),
            template: "file:///{fileAbsolute}",
            action: .open,
            explanation: .Preferences.mappingPresetsDefaultAppExplanation
        ),
        MappingPreset(
            label: .Preferences.mappingPresetsCyberduckLabel,
            defaultName: "Cyberduck",
            template: "sftp://{user}@{host}/{fileAbsolute}",
            action: .open,
            explanation: .Preferences.mappingPresetsCyberduckExplanation
        ),
        MappingPreset(
            label: .Preferences.mappingPresetsSwizzinLabel,
            defaultName: "Swizzin Web",
            template: "https://{user}:{password-encoded}@{host}/transmission.downloads/{folder}/{file}",
            action: .open,
            explanation: .Preferences.mappingPresetsSwizzinExplanation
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
                    Text(
                        .Preferences.mappingPlaceholdersReferenceResolvesTitle(
                            token: OpenMappingPlaceholders.Token.file)
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    Text(.Preferences.mappingPlaceholdersReferenceSingleFile(example: "myfile.txt"))
                    Text(.Preferences.mappingPlaceholdersReferenceMultiFile(example: ("Series1/")))
                    Text(.Preferences.mappingPlaceholdersReferenceFilesTab(example: ("Series1/Episode1")))
                    Text(
                        .Preferences.mappingPlaceholdersReferenceAbsolute(
                            token: OpenMappingPlaceholders.Token.fileAbsolute)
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
