// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore

#if DEBUG
import TransmissionTestSupport
#endif

/// Key-value overview of the selected torrent: transfer state up top, then
/// immutable torrent metadata, then location/labels/priority.
struct InspectorGeneralTab: View {
    let torrent: Torrent
    @Environment(TorrentStore.self) private var store
    @Environment(TagColorStore.self) private var tagColors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                transferSection
                metadataSection
                locationSection
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var transferSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Transfer")
                .font(.headline)

            ProgressBar(value: torrent.displayProgress, tint: Color(nsColor: torrent.progressNSColor))

            Text(progressCaption)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let error = torrent.error {
                Label {
                    LinkableText(text: error.displayMessage, color: .red)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .font(.caption)
                .foregroundStyle(.red)
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    Text("State")
                        .foregroundStyle(.secondary)
                        .gridColumnAlignment(.trailing)
                    statusBadge
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                row("Download", ColumnFormatters.humanizedSpeed(torrent.downloadSpeed))
                row("Upload", ColumnFormatters.humanizedSpeed(torrent.uploadSpeed))
                row("Time left", ColumnFormatters.humanizedETA(torrent.eta, status: torrent.status))
                row("Ratio", ColumnFormatters.ratio(torrent.ratio))
                row("Peers", peersSummary)
                row("Downloaded", ColumnFormatters.humanizedSize(torrent.downloadedEver))
                row("Uploaded", ColumnFormatters.humanizedSize(torrent.uploadedEver))
                row("Last activity") {
                    // Re-evaluated every minute: an idle torrent's poll data stops
                    // changing, so without the timeline "Just now" would never age.
                    TimelineView(.everyMinute) { context in
                        valueText(ColumnFormatters.lastActivity(torrent.lastActivityAt, now: context.date))
                    }
                }
            }
            .font(.callout)
            .padding(.top, 4)
        }
    }

    /// Immutable facts about the torrent itself — what the .torrent encodes.
    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Metadata")
                .font(.headline)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                nameRow
                row("Size", ColumnFormatters.humanizedSize(torrent.size))
                row(
                    "Pieces",
                    "\(torrent.pieces.formatted()) × \(ColumnFormatters.humanizedSize(torrent.pieceSize))")
                row("Added", torrent.addedAt.formatted(date: .abbreviated, time: .shortened))
                if let createdAt = torrent.createdAt {
                    row(
                        "Created",
                        createdAt.formatted(date: .abbreviated, time: .shortened))
                }
                if let creator = torrent.creator {
                    row("Creator", creator)
                }
                commentRow
                row("Private", torrent.isPrivate ? "Yes" : "No")
                magnetRow
                row("Hash", torrent.hash, monospaced: true)
            }
            .font(.callout)
        }
    }

    /// Where the data lives and how it's organised — mutable, action-adjacent.
    private var locationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Location & Labels")
                .font(.headline)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                locationRow
                labelsRow
                priorityRow
                trackerRow
            }
            .font(.callout)
        }
    }

    /// Wraps instead of truncating: the name is the one value worth reading whole.
    private var nameRow: some View {
        GridRow(alignment: .firstTextBaseline) {
            Text("Name")
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(torrent.name)
                    .lineLimit(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if store.actionsEnabled {
                    Button {
                        store.openRenameTorrent(for: torrent.id)
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .buttonStyle(.borderless)
                    .help("Rename…")
                    .accessibilityLabel("Rename Torrent")
                }
            }
        }
    }

    private var locationRow: some View {
        GridRow {
            Text("Location")
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            HStack(spacing: 4) {
                Text(locationDisplay)
                    .font(.callout.monospaced())
                    .monospacedDigit()
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(torrent.downloadFolder)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if store.actionsEnabled {
                    Spacer()
                    Button {
                        store.openSetLocation(for: [torrent.id])
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.borderless)
                    .help("Set Location…")
                    .accessibilityLabel("Set Location")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Shown relative to the daemon's default download dir when nested inside
    /// it, otherwise the full path (e.g. a folder outside the download root).
    private var locationDisplay: String {
        let relative = relativeDownloadFolder(torrent.downloadFolder, relativeTo: store.list.downloadDirectory)
        if relative.isEmpty { return store.list.downloadDirectory ?? torrent.downloadFolder }
        return relative
    }

    private var statusBadge: some View {
        Text(torrent.status.displayLabel)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(torrent.status.displayColor)
            .background(torrent.status.displayColor.opacity(0.14), in: Capsule())
    }

    private var progressCaption: String {
        let downloaded = Int64(Double(torrent.size) * torrent.progress)
        let size = String(
            localized:
                "\(ColumnFormatters.humanizedSize(downloaded)) of \(ColumnFormatters.humanizedSize(torrent.size))"
        )
        let pieces = String(localized: "\(torrent.havePieces) of \(torrent.pieces) pieces")
        return "\(size) · \(pieces)"
    }

    private var peersSummary: String {
        let peers = String(
            localized: "\(torrent.connectedPeerCount) connected of \(torrent.availablePeerCount)")
        let seeds = String(localized: "\(torrent.seedCount) seeds")
        return "\(peers) · \(seeds)"
    }

    private var trackerRow: some View {
        GridRow {
            Text("Tracker")
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            LinkableText(text: torrent.primaryTracker)
                .font(.callout)
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var commentRow: some View {
        GridRow {
            Text("Comment")
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            if let comment = torrent.comment, !comment.isEmpty {
                LinkableText(text: comment)
                    .font(.callout)
                    .lineLimit(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("None")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var magnetRow: some View {
        GridRow {
            Text("Magnet")
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            if let magnet = torrent.magnetLink {
                Text(magnet)
                    .font(.callout.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(magnet)
            } else {
                Text("None")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var labelsRow: some View {
        GridRow {
            Text("Labels")
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            HStack(spacing: 4) {
                if torrent.labels.isEmpty {
                    Text("None")
                        .foregroundStyle(.tertiary)
                } else {
                    ForEach(torrent.labels, id: \.self) { label in
                        labelChip(label)
                    }
                }
                if store.actionsEnabled && store.session.supportsLabels {
                    Spacer()
                    Button {
                        store.openEditLabels(for: [torrent.id])
                    } label: {
                        Image(systemName: "tag")
                    }
                    .buttonStyle(.borderless)
                    .help("Edit Labels…")
                    .accessibilityLabel("Edit Labels")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var priorityRow: some View {
        GridRow {
            Text("Priority")
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            HStack(spacing: 6) {
                Image(systemName: torrent.priority.systemImage)
                    .foregroundStyle(torrent.priority.displayColor)
                Picker("Priority", selection: priorityBinding) {
                    ForEach(TorrentPriority.allCases, id: \.self) { priority in
                        Text(priority.displayLabel).tag(priority)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 96, alignment: .leading)
                .disabled(!store.actionsEnabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Priority: \(torrent.priority.displayLabel)")
        }
    }

    private var priorityBinding: Binding<TorrentPriority> {
        Binding(
            get: { torrent.priority },
            set: { newPriority in
                guard newPriority != torrent.priority else { return }
                Task { await store.actions.setPriority([torrent.id], priority: newPriority) }
            }
        )
    }

    private func labelChip(_ label: String) -> some View {
        TagPill(label: label, color: tagColors.color(for: label))
    }

    private func row(_ label: LocalizedStringKey, _ value: String, monospaced: Bool = false) -> some View {
        row(label) { valueText(value, monospaced: monospaced) }
    }

    private func row(_ label: LocalizedStringKey, @ViewBuilder value: () -> some View) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            value()
        }
    }

    private func valueText(_ value: String, monospaced: Bool = false) -> some View {
        Text(value)
            .font(monospaced ? .callout.monospaced() : .callout)
            .monospacedDigit()
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview {
    InspectorGeneralTab(torrent: Torrent.samples[4])
        .environment(TorrentStore(service: MockTorrentService()))
        .environment(TagColorStore())
        .frame(width: 322, height: 640)
}
#endif
