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
            String(localized: "The server rejected the username or password.")
        case .network(let urlError):
            urlError.localizedDescription
        case .decoding(let detail):
            String(localized: "Could not read the server's response: \(detail)")
        case .serverError(let message):
            String(localized: "The server reported an error: \(message)")
        case .sessionConflict:
            String(localized: "The server kept rejecting the session. It may be restarting.")
        case .invalidResponse(let detail):
            String(localized: "The server sent an unexpected response: \(detail)")
        case .http(let status, _):
            String(localized: "The server returned HTTP \(status).")
        case .torrentDuplicate(let name):
            String(localized: "“\(name)” is already in your list.")
        }
    }
}

extension TorrentServiceError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notConnected:
            String(localized: "No server is connected.")
        case .featureSupportUnknown(.labels):
            String(localized: "Couldn't check whether the server supports labels. Try again in a moment.")
        case .featureSupportUnknown(.trackerEditing):
            String(localized: "Couldn't check whether the server supports editing trackers. Try again in a moment.")
        case .featureUnsupported(.labels, let rpcVersion):
            String(localized: "This server (RPC version \(rpcVersion)) doesn't support labels.")
        case .featureUnsupported(.trackerEditing, let rpcVersion):
            String(localized: "This server (RPC version \(rpcVersion)) doesn't support editing trackers.")
        case .torrentNotFound:
            String(localized: "The server no longer has this torrent.")
        }
    }
}

extension TorrentAddError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .fileTooLarge: String(localized: "That torrent file is too large to add.")
        case .notConnected: String(localized: "Connect to a server before adding a torrent.")
        }
    }
}

extension ServerProfileLoadError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .quarantined(let backupName):
            String(
                localized:
                    "Your server list couldn't be read. A copy was saved as \(backupName) in the app's data folder."
            )
        case .unreadableNotMoved(let fileName):
            String(
                localized:
                    "Your server list couldn't be read, and \(fileName) couldn't be moved aside. Changes to servers won't be saved until you move it out of the app's data folder and relaunch."
            )
        }
    }
}

extension SnapshotError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .captureUnsupported:
            return String(localized: "Snapshot capture requires a live server connection.")
        case .leakDetected(let details):
            let shown = details.prefix(5).joined(separator: "\n")
            let found = LocalizedText.inflected("^[\(details.count) value](inflect: true)")
            let message = String(
                localized: """
                    The snapshot was not saved: the privacy check still found \
                    \(found) that looked identifying after redaction. This is a bug \
                    in the app's redaction, not a problem with your server. Please \
                    report it with this message.
                    """)
            guard details.count > 5 else { return "\(message)\n\(shown)" }
            let more = LocalizedText.inflected("…and ^[\(details.count - 5) more value](inflect: true).")
            return "\(message)\n\(shown)\n\(more)"
        case .malformed(let message):
            return String(localized: "The snapshot could not be built: \(message)")
        case .unsupportedVersion(let version):
            return String(
                localized:
                    "Snapshot format version \(version) is not supported by this build (expected \(snapshotFormatVersion))."
            )
        case .torrentNotFound(let id):
            return String(localized: "The snapshot does not contain torrent \(id).")
        case .replayReadOnly:
            return String(localized: "Snapshot replays are read-only, so actions are disabled.")
        }
    }
}

extension ActionError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .failed(let message): message
        case .underlying(let error): error.localizedDescription
        case .notConnected: String(localized: "Not connected to a server.")
        case .torrentNotInList: String(localized: "The torrent is no longer in the list.")
        case .portStatusUnavailable:
            String(localized: "The connected server couldn't report its port status.")
        case .torrentDuplicate(let name): String(localized: "“\(name)” is already in your list.")
        }
    }

    /// Alert title for the failure.
    var title: LocalizedStringResource {
        switch self {
        case .torrentDuplicate: "Already in List"
        default: "Action Failed"
        }
    }
}
