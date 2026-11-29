// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

//
//  DeveloperPrefsPane.swift
//  TransmissionSwift
//

import AppKit
import SwiftUI
import TransmissionCore
import UniformTypeIdentifiers

/// Developer tooling, tucked away in Preferences. Currently just snapshot
/// capture: dump the connected daemon's full state as an anonymised JSON file
/// for bug reports / agent repros (see `doc/snapshot-replay.md`).
struct DeveloperPrefsPane: View {
    @Environment(TorrentStore.self) private var torrentStore
    @Environment(TagColorStore.self) private var tagColors

    // Per-capture options — defaults favour identifying-friendly, focused
    // captures; never persisted.
    @State private var includeNames = true
    @State private var anonymizeTrackers = true
    @State private var includeHashes = false
    @State private var preserveTimestamps = false
    @State private var respectFilters = true
    @State private var limitEnabled = true
    @State private var limitValue = 10
    @State private var isCapturing = false
    @State private var captureResult: CaptureResult?

    private enum CaptureResult: Identifiable {
        case saved(url: URL, result: SnapshotCaptureResult)
        case failed(String)

        var id: String {
            switch self {
            case .saved(let url, _): return "saved-\(url.path)"
            case .failed(let message): return "failed-\(message)"
            }
        }
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label(.Preferences.developerPrefsSnapshotsTitle, systemImage: "camera")
                    Text(
                        .Preferences.developerPrefsSnapshotsMessage
                    )
                    .foregroundStyle(.secondary)
                    .font(.callout)
                    .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                Toggle(.Preferences.developerPrefsScopeRespectFiltersToggle, isOn: $respectFilters)
                Toggle(.Preferences.developerPrefsScopeLimitCountToggle, isOn: $limitEnabled)
                if limitEnabled {
                    NumberRow(
                        title: .Preferences.developerPrefsScopeMaxTorrentsLabel, value: $limitValue, format: .number)
                }
            } header: {
                Text(.Preferences.developerPrefsScopeSectionTitle)
            } footer: {
                Text(
                    .Preferences.developerPrefsScopeFooter
                )
            }
            Section {
                Toggle(.Preferences.developerPrefsAnonymiseNamesToggle, isOn: $includeNames)
                Toggle(.Preferences.developerPrefsAnonymiseTrackersToggle, isOn: $anonymizeTrackers)
                Toggle(.Preferences.developerPrefsAnonymiseHashesToggle, isOn: $includeHashes)
                Toggle(.Preferences.developerPrefsAnonymiseTimestampsToggle, isOn: $preserveTimestamps)
            } header: {
                Text(.Preferences.developerPrefsAnonymiseSectionTitle)
            } footer: {
                Text(
                    .Preferences.developerPrefsAnonymiseFooter
                )
            }
            Section {
                Button {
                    captureSnapshot()
                } label: {
                    HStack {
                        if isCapturing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "camera.fill")
                        }
                        Text(
                            isCapturing
                                ? .Preferences.developerPrefsCapturingButton : .Preferences.developerPrefsCaptureButton)
                    }
                }
                .disabled(isCapturing || !isConnected)
                .accessibilityIdentifier("captureSnapshotButton")
            } footer: {
                if !isConnected {
                    Text(.Preferences.developerPrefsNotConnectedFooter)
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, alignment: .top)
        .alert(item: $captureResult) { result in
            switch result {
            case .saved(let url, let capture):
                let captured = String(
                    localized:
                        .Preferences.developerPrefsCapturedCount(
                            captured: capture.torrentCount, total: torrentStore.list.torrents.count)
                )
                return Alert(
                    title: Text(.Preferences.developerPrefsSavedAlertTitle),
                    message: Text(
                        verbatim: "\(captured)\n\(capture.summary.summaryText)\n\n\(url.path)")
                )
            case .failed(let message):
                return Alert(title: Text(.Preferences.developerPrefsFailedAlertTitle), message: Text(message))
            }
        }
    }

    private var isConnected: Bool {
        if case .connected = torrentStore.connection { return true }
        return false
    }

    private func captureSnapshot() {
        let panel = NSSavePanel()
        panel.title = String(localized: .Preferences.developerPrefsSavePanelTitle)
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = Self.defaultSnapshotName()
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        isCapturing = true
        Task { @MainActor in
            defer { isCapturing = false }
            do {
                let options = SnapshotRedactionOptions(
                    includeNames: includeNames,
                    anonymizeTrackers: anonymizeTrackers,
                    includeHashes: includeHashes,
                    preserveTimestamps: preserveTimestamps,
                    maxTorrents: limitEnabled ? limitValue : nil,
                    respectFilters: respectFilters
                )
                let result = try await torrentStore.captureSnapshot(
                    to: url, options: options, tagColors: tagColors.colors)
                captureResult = .saved(url: url, result: result)
            } catch {
                captureResult = .failed(error.localizedDescription)
            }
        }
    }

    private static func defaultSnapshotName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "snapshot-\(formatter.string(from: Date())).json"
    }
}

extension SnapshotRedactionSummary {
    /// Summary for the capture-complete alert.
    fileprivate var summaryText: String {
        var parts: [String] = []
        if trackerURLs > 0 {
            parts.append(String(localized: .Preferences.developerPrefsRedactedTrackerLinks(count: trackerURLs)))
        }
        if passkeysStripped > 0 {
            parts.append(String(localized: .Preferences.developerPrefsRedactedPasskeys(count: passkeysStripped)))
        }
        if peerIPs > 0 {
            parts.append(String(localized: .Preferences.developerPrefsRedactedPeerAddresses(count: peerIPs)))
        }
        if names > 0 { parts.append(String(localized: .Preferences.developerPrefsRedactedNames(count: names))) }
        if hashes > 0 { parts.append(String(localized: .Preferences.developerPrefsRedactedHashes(count: hashes))) }
        if paths > 0 { parts.append(String(localized: .Preferences.developerPrefsRedactedPaths(count: paths))) }
        if freeTextFields > 0 {
            parts.append(String(localized: .Preferences.developerPrefsRedactedMessages(count: freeTextFields)))
        }
        let redacted =
            parts.isEmpty
            ? String(localized: .Preferences.developerPrefsRedactedNothing)
            : String(
                localized: .Preferences.developerPrefsRedactedSummary(
                    items: ListFormatter.localizedString(byJoining: parts)))
        guard timestampsShifted else { return redacted }
        return "\(redacted) \(String(localized: .Preferences.developerPrefsRedactedTimestampsShifted))"
    }
}

#if DEBUG
#Preview("Developer — Connected") {
    DeveloperPrefsPane()
        .environment(prefsPreviewStore)
        .environment(TagColorStore())
        .frame(minWidth: 620, minHeight: 520)
}
#endif
