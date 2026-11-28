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
                    Label("Snapshots", systemImage: "camera")
                    Text(
                        "Snapshot the connected daemon's state into one JSON file for bug reports and automated repros. Torrent names are kept so you can refer to specific torrents. Tracker hosts, peer IPs, paths, and timestamps are scrubbed by default."
                    )
                    .foregroundStyle(.secondary)
                    .font(.callout)
                    .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                Toggle("Only capture torrents visible with current filters", isOn: $respectFilters)
                Toggle("Limit torrent count", isOn: $limitEnabled)
                if limitEnabled {
                    LabeledContent("Max torrents") {
                        TextField("", value: $limitValue, format: .number)
                            .frame(width: 52)
                    }
                }
            } header: {
                Text("Scope")
            } footer: {
                Text(
                    "By default a capture covers the 10 torrents you're looking at, with your filters and sort order applied. Turn both options off to capture everything."
                )
            }
            Section {
                Toggle("Include torrent names", isOn: $includeNames)
                Toggle("Anonymise tracker names", isOn: $anonymizeTrackers)
                Toggle("Include infohashes", isOn: $includeHashes)
                Toggle("Preserve timestamps", isOn: $preserveTimestamps)
            } header: {
                Text("Anonymisation")
            } footer: {
                Text(
                    "Torrent names and labels stay readable so you can point at a specific torrent. Tracker hosts, infohashes, and timestamps are replaced by default. Use the toggles above to keep the real values. Passkeys are always stripped."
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
                        Text(isCapturing ? "Capturing…" : "Capture Snapshot…")
                    }
                }
                .disabled(isCapturing || !isConnected)
                .accessibilityIdentifier("captureSnapshotButton")
            } footer: {
                Text(
                    isConnected
                        ? "Captures the currently connected server's state."
                        : "Connect to a server first. Capture needs a live connection."
                )
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, alignment: .top)
        .alert(item: $captureResult) { result in
            switch result {
            case .saved(let url, let capture):
                Alert(
                    title: Text("Snapshot Saved"),
                    message: Text(
                        "Captured ^[\(capture.torrentCount) torrent](inflect: true) out of \(torrentStore.list.torrents.count) from \(torrentStore.list.downloadDirectory ?? "the connected server").\n\(capture.summary.summaryText)\n\n\(url.path)"
                    )
                )
            case .failed(let message):
                Alert(title: Text("Capture Failed"), message: Text(message))
            }
        }
    }

    private var isConnected: Bool {
        if case .connected = torrentStore.connection { return true }
        return false
    }

    private func captureSnapshot() {
        let panel = NSSavePanel()
        panel.title = "Save Snapshot"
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

#if DEBUG
extension SnapshotRedactionSummary {
    /// Summary for the capture-complete alert.
    fileprivate var summaryText: String {
        var parts: [String] = []
        if trackerURLs > 0 {
            parts.append(LocalizedText.inflected("^[\(trackerURLs) tracker link](inflect: true)"))
        }
        if passkeysStripped > 0 {
            parts.append(LocalizedText.inflected("^[\(passkeysStripped) passkey](inflect: true)"))
        }
        if peerIPs > 0 {
            parts.append(LocalizedText.inflected("^[\(peerIPs) peer address](inflect: true)"))
        }
        if names > 0 { parts.append(LocalizedText.inflected("^[\(names) name](inflect: true)")) }
        if hashes > 0 { parts.append(LocalizedText.inflected("^[\(hashes) hash](inflect: true)")) }
        if paths > 0 { parts.append(LocalizedText.inflected("^[\(paths) path](inflect: true)")) }
        if freeTextFields > 0 {
            parts.append(LocalizedText.inflected("^[\(freeTextFields) message](inflect: true)"))
        }
        let redacted =
            parts.isEmpty
            ? String(localized: "Nothing was redacted.")
            : String(
                localized: "Redacted \(ListFormatter.localizedString(byJoining: parts)).",
                comment: "The list holds counts such as “3 tracker links”.")
        guard timestampsShifted else { return redacted }
        return "\(redacted) \(String(localized: "Timestamps were shifted."))"
    }
}

#Preview("Developer — Connected") {
    DeveloperPrefsPane()
        .environment(prefsPreviewStore)
        .environment(TagColorStore())
        .frame(minWidth: 620, minHeight: 520)
}
#endif
