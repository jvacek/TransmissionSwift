// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import TransmissionCore

/// Grouping for the header's column-visibility menu. The native AppKit header
/// menu is a flat list — with 30+ columns that's unfindable, so the table
/// installs a custom grouped menu (see the coordinator's header menu) with one
/// submenu per group.
enum TorrentTableColumnGroup: CaseIterable {
    case general
    case transfer
    case dates
    case totals
    case limits

    var title: String {
        switch self {
        case .general: String(localized: .TorrentList.torrentListColumnGroupGeneral)
        case .transfer: String(localized: .TorrentList.torrentListColumnGroupTransfer)
        case .dates: String(localized: .TorrentList.torrentListColumnGroupDates)
        case .totals: String(localized: .TorrentList.torrentListColumnGroupTotals)
        case .limits: String(localized: .TorrentList.torrentListColumnGroupLimits)
        }
    }
}

struct TorrentTableColumnSpec {
    let column: TableColumn
    /// Full name, for the column menus.
    let title: LocalizedStringResource
    let group: TorrentTableColumnGroup
    let minWidth: CGFloat
    let idealWidth: CGFloat
    let maxWidth: CGFloat
    let hiddenByDefault: Bool
    /// SF Symbol drawn before `headerTitle`, for columns whose header is
    /// shortened to fit.
    var headerSymbol: String? = nil
    var headerTitle: LocalizedStringResource? = nil

    var identifier: NSUserInterfaceItemIdentifier {
        NSUserInterfaceItemIdentifier(column.rawValue)
    }
}

enum TorrentTableColumns {
    static let all: [TorrentTableColumnSpec] = [
        TorrentTableColumnSpec(
            column: .name, title: .TorrentList.torrentListColumnName, group: .general,
            minWidth: 240, idealWidth: 400, maxWidth: 800, hiddenByDefault: false),
        TorrentTableColumnSpec(
            column: .size, title: .TorrentList.torrentListColumnSize, group: .general,
            minWidth: 54, idealWidth: 74, maxWidth: 120, hiddenByDefault: false),
        TorrentTableColumnSpec(
            column: .progress, title: .TorrentList.torrentListColumnProgress, group: .general,
            minWidth: 80, idealWidth: 130, maxWidth: 200, hiddenByDefault: false),
        TorrentTableColumnSpec(
            column: .downloadSpeed, title: .TorrentList.torrentListColumnDownloadSpeed, group: .transfer,
            minWidth: 70, idealWidth: 95, maxWidth: 130, hiddenByDefault: false,
            headerSymbol: "arrow.down", headerTitle: .TorrentList.torrentListColumnSpeedHeader),
        TorrentTableColumnSpec(
            column: .uploadSpeed, title: .TorrentList.torrentListColumnUploadSpeed, group: .transfer,
            minWidth: 70, idealWidth: 95, maxWidth: 130, hiddenByDefault: false,
            headerSymbol: "arrow.up", headerTitle: .TorrentList.torrentListColumnSpeedHeader),
        TorrentTableColumnSpec(
            column: .eta, title: .TorrentList.torrentListColumnEta, group: .transfer,
            minWidth: 52, idealWidth: 66, maxWidth: 100, hiddenByDefault: false),
        TorrentTableColumnSpec(
            column: .ratio, title: .TorrentList.torrentListColumnRatio, group: .transfer,
            minWidth: 50, idealWidth: 60, maxWidth: 90, hiddenByDefault: false),
        TorrentTableColumnSpec(
            column: .addedAt, title: .TorrentList.torrentListColumnAdded, group: .dates,
            minWidth: 72, idealWidth: 100, maxWidth: 150, hiddenByDefault: false),
        TorrentTableColumnSpec(
            column: .primaryTracker, title: .TorrentList.torrentListColumnTracker, group: .general,
            minWidth: 80, idealWidth: 120, maxWidth: 200, hiddenByDefault: false),
        TorrentTableColumnSpec(
            column: .connectedPeers, title: .TorrentList.torrentListColumnPeers, group: .transfer,
            minWidth: 50, idealWidth: 65, maxWidth: 100, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .availablePeers, title: .TorrentList.torrentListColumnAvailablePeers, group: .transfer,
            minWidth: 60, idealWidth: 80, maxWidth: 110, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .seeds, title: .TorrentList.torrentListColumnSeeds, group: .transfer,
            minWidth: 45, idealWidth: 60, maxWidth: 90, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .status, title: .TorrentList.torrentListColumnStatus, group: .general,
            minWidth: 80, idealWidth: 100, maxWidth: 150, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .label, title: .TorrentList.torrentListColumnLabels, group: .general,
            minWidth: 80, idealWidth: 120, maxWidth: 200, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .priority, title: .TorrentList.torrentListColumnPriority, group: .general,
            minWidth: 70, idealWidth: 90, maxWidth: 130, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .queuePosition, title: .TorrentList.torrentListColumnQueue, group: .general,
            minWidth: 50, idealWidth: 65, maxWidth: 100, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .errorMessage, title: .TorrentList.torrentListColumnError, group: .general,
            minWidth: 100, idealWidth: 200, maxWidth: 400, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .pieces, title: .TorrentList.torrentListColumnPieces, group: .general,
            minWidth: 70, idealWidth: 90, maxWidth: 130, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .downloadFolder, title: .TorrentList.torrentListColumnFolder, group: .general,
            minWidth: 120, idealWidth: 200, maxWidth: 400, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .hash, title: .TorrentList.torrentListColumnHash, group: .general,
            minWidth: 100, idealWidth: 200, maxWidth: 400, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .completedAt, title: .TorrentList.torrentListColumnCompleted, group: .dates,
            minWidth: 72, idealWidth: 100, maxWidth: 150, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .startedAt, title: .TorrentList.torrentListColumnStarted, group: .dates,
            minWidth: 72, idealWidth: 100, maxWidth: 150, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .lastActivityAt, title: .TorrentList.torrentListColumnLastActive, group: .dates,
            minWidth: 72, idealWidth: 100, maxWidth: 150, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .downloadedEver, title: .TorrentList.torrentListColumnTotalDownloaded, group: .totals,
            minWidth: 60, idealWidth: 80, maxWidth: 120, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .uploadedEver, title: .TorrentList.torrentListColumnTotalUploaded, group: .totals,
            minWidth: 60, idealWidth: 80, maxWidth: 120, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .leftUntilDone, title: .TorrentList.torrentListColumnRemaining, group: .totals,
            minWidth: 60, idealWidth: 80, maxWidth: 120, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .sizeWhenDone, title: .TorrentList.torrentListColumnSizeWhenDone, group: .totals,
            minWidth: 70, idealWidth: 95, maxWidth: 130, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .secondsDownloading, title: .TorrentList.torrentListColumnDownloadTime, group: .dates,
            minWidth: 70, idealWidth: 90, maxWidth: 120, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .secondsSeeding, title: .TorrentList.torrentListColumnSeedingTime, group: .dates,
            minWidth: 70, idealWidth: 90, maxWidth: 120, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .downloadLimit, title: .TorrentList.torrentListColumnDownloadLimit, group: .limits,
            minWidth: 60, idealWidth: 80, maxWidth: 110, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .uploadLimit, title: .TorrentList.torrentListColumnUploadLimit, group: .limits,
            minWidth: 60, idealWidth: 80, maxWidth: 110, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .seedRatioLimit, title: .TorrentList.torrentListColumnRatioLimit, group: .limits,
            minWidth: 60, idealWidth: 80, maxWidth: 110, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .seedIdleLimit, title: .TorrentList.torrentListColumnIdleLimit, group: .limits,
            minWidth: 60, idealWidth: 80, maxWidth: 110, hiddenByDefault: true),
        TorrentTableColumnSpec(
            column: .peerLimit, title: .TorrentList.torrentListColumnPeerLimit, group: .limits,
            minWidth: 55, idealWidth: 70, maxWidth: 100, hiddenByDefault: true),
    ]

    static let cellReuseIdentifierPrefix = "torrentCell."
}
