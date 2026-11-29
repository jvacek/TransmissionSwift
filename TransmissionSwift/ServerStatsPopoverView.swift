// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore
import TransmissionRPC

/// Popover shown from the status-bar info icon: lifetime ("all time") and
/// current-session transfer statistics from `session-stats`.
struct ServerStatsPopoverView: View {
    @Environment(TorrentStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let stats = store.session.sessionStats {
                section(.App.serverStatsCurrentSection, stats.currentStats, showsSessionCount: false)
                Divider()
                section(.App.serverStatsAllTimeSection, stats.cumulativeStats, showsSessionCount: true)
            } else {
                Text(.App.serverStatsUnavailable)
                    .foregroundStyle(.secondary)
                Text(.App.serverStatsUnavailableCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 280, alignment: .leading)
        .task { await store.session.refreshSessionStats() }
    }

    private func section(
        _ title: LocalizedStringResource, _ stats: SessionStats.Stats, showsSessionCount: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.headline)
            row(.App.serverStatsDownloadedLabel, ColumnFormatters.humanizedSize(stats.downloadedBytes))
            row(.App.serverStatsUploadedLabel, ColumnFormatters.humanizedSize(stats.uploadedBytes))
            row(.App.serverStatsRatioLabel, ratioText(stats))
            row(.App.serverStatsFilesAddedLabel, "\(stats.filesAdded)")
            row(.App.serverStatsActiveTimeLabel, ColumnFormatters.humanizedDuration(stats.secondsActive))
            if showsSessionCount {
                row(.App.serverStatsSessionsLabel, "\(stats.sessionCount)")
            }
        }
    }

    private func row(_ label: LocalizedStringResource, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .monospacedDigit()
        }
    }

    private func ratioText(_ stats: SessionStats.Stats) -> String {
        guard stats.downloadedBytes > 0 else { return "\u{2014}" }
        let ratio = Double(stats.uploadedBytes) / Double(stats.downloadedBytes)
        return ratio.formatted(.number.precision(.fractionLength(2)))
    }
}
