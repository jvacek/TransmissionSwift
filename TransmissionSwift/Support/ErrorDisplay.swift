// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import TransmissionCore
import TransmissionRPC

// The packages throw typed errors and hold no copy; every user-facing error
// message lives here. The conformances are retroactive so that
// `error.localizedDescription`, alerts and App Intents all pick up the
// localised text without each call site mapping errors by hand. Associated
// strings are daemon data or diagnostics and are interpolated, not translated.

extension TransmissionError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unauthorized:
            String(localized: .Support.rpcErrorUnauthorized)
        case .network(let urlError):
            urlError.localizedDescription
        case .decoding(let detail):
            String(localized: .Support.rpcErrorDecoding(detail: detail))
        case .serverError(let message):
            String(localized: .Support.rpcErrorServerError(message: message))
        case .sessionConflict:
            String(localized: .Support.rpcErrorSessionConflict)
        case .invalidResponse(let detail):
            String(localized: .Support.rpcErrorInvalidResponse(detail: detail))
        case .http(let status, _):
            String(localized: .Support.rpcErrorHttp(status: status))
        case .torrentDuplicate(let name):
            String(localized: .Support.rpcErrorTorrentDuplicate(name: name))
        }
    }
}

extension TorrentServiceError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notConnected:
            String(localized: .Support.serviceErrorNotConnected)
        case .featureSupportUnknown(.labels):
            String(localized: .Support.serviceErrorLabelsSupportUnknown)
        case .featureSupportUnknown(.trackerEditing):
            String(localized: .Support.serviceErrorTrackerEditingSupportUnknown)
        case .featureUnsupported(.labels, let rpcVersion):
            String(localized: .Support.serviceErrorLabelsUnsupported(rpcVersion: rpcVersion))
        case .featureUnsupported(.trackerEditing, let rpcVersion):
            String(localized: .Support.serviceErrorTrackerEditingUnsupported(rpcVersion: rpcVersion))
        case .torrentNotFound:
            String(localized: .Support.serviceErrorTorrentNotFound)
        }
    }
}

extension TorrentAddError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .fileTooLarge: String(localized: .Support.addErrorFileTooLarge)
        case .notConnected: String(localized: .Support.addErrorNotConnected)
        }
    }
}

extension ServerProfileLoadError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .quarantined(let backupName):
            String(
                localized:
                    .Support.serverListErrorQuarantined(fileName: backupName)
            )
        case .unreadableNotMoved(let fileName):
            String(
                localized:
                    .Support.serverListErrorUnreadableNotMoved(fileName: fileName)
            )
        }
    }
}

extension SnapshotError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .captureUnsupported:
            return String(localized: .Support.snapshotErrorCaptureUnsupported)
        case .leakDetected(let details):
            let shown = details.prefix(5).joined(separator: "\n")
            let message = String(localized: .Support.snapshotErrorLeakDetected(count: details.count))
            guard details.count > 5 else { return "\(message)\n\(shown)" }
            let more = String(localized: .Support.snapshotErrorMoreValues(count: details.count - 5))
            return "\(message)\n\(shown)\n\(more)"
        case .malformed(let message):
            return String(localized: .Support.snapshotErrorMalformed(detail: message))
        case .unsupportedVersion(let version):
            return String(
                localized:
                    .Support.snapshotErrorUnsupportedVersion(version: version, expectedVersion: snapshotFormatVersion)
            )
        case .torrentNotFound(let id):
            return String(localized: .Support.snapshotErrorTorrentNotFound(torrentID: id))
        case .replayReadOnly:
            return String(localized: .Support.snapshotErrorReplayReadOnly)
        }
    }
}

extension ActionError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .failed(let message): message
        case .underlying(let error): error.localizedDescription
        case .notConnected: String(localized: .Support.actionErrorNotConnected)
        case .torrentNotInList: String(localized: .Support.actionErrorTorrentNotInList)
        case .portStatusUnavailable:
            String(localized: .Support.actionErrorPortStatusUnavailable)
        case .torrentDuplicate(let name): String(localized: .Support.actionErrorTorrentDuplicate(name: name))
        }
    }

    /// Alert title for the failure.
    var title: LocalizedStringResource {
        switch self {
        case .torrentDuplicate: .Support.actionErrorDuplicateTitle
        default: .Support.actionErrorFailedTitle
        }
    }
}
