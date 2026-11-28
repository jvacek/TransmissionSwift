// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import TransmissionCore
import TransmissionRPC

@testable import TransmissionSwift

/// The packages throw typed errors; these check the app's retroactive
/// `LocalizedError` conformances reach `localizedDescription`.
@Suite("ErrorDisplay")
struct ErrorDisplayTests {
    @Test func httpErrorShowsStatusButNotBody() {
        let error: any Error = TransmissionError.http(status: 404, body: "Wrong RPC path")
        #expect(error.localizedDescription.contains("404"))
        #expect(!error.localizedDescription.contains("Wrong RPC path"))
    }

    @Test func loadErrorNamesTheBackup() {
        let error: any Error = ServerProfileLoadError.quarantined(backupName: "servers.json.corrupt-1")
        #expect(error.localizedDescription.contains("servers.json.corrupt-1"))
    }

    @Test func actionErrorRendersTheUnderlyingError() {
        let action = ActionError.from(TorrentAddError.notConnected)
        #expect(action.localizedDescription == TorrentAddError.notConnected.localizedDescription)
        #expect(action.localizedDescription == "Connect to a server before adding a torrent.")
    }

    @Test func duplicateGetsItsOwnTitle() {
        let action = ActionError.from(TransmissionError.torrentDuplicate(name: "Debian"))
        #expect(action.localizedDescription == "“Debian” is already in your list.")
        #expect(String(localized: action.title) == "Already in List")
        #expect(String(localized: ActionError.notConnected.title) == "Action Failed")
    }

    @Test func torrentErrorPrefersTheDaemonsWording() {
        #expect(TorrentError.daemon(code: 2, message: "Disk full").displayMessage == "Disk full")
        #expect(TorrentError.daemon(code: 3, message: "").displayMessage == "Error 3")
        #expect(TorrentError.allTrackersFailed(reasons: []).displayMessage == "All trackers failed")
        #expect(
            TorrentError.allTrackersFailed(reasons: ["Timed out", "Refused"]).displayMessage
                == "All trackers failed: Timed out and Refused")
    }

    @Test func trackerStatusFallsBackWhenTheDaemonGaveNoReason() {
        #expect(TrackerAnnounceStatus.failed(reason: "").displayMessage == "Announce failed")
        #expect(TrackerAnnounceStatus.failed(reason: "Refused").displayMessage == "Refused")
        #expect(TrackerAnnounceStatus.notYetAnnounced.displayMessage == "Not yet announced")
        #expect(TrackerAnnounceStatus.unknown.displayMessage.isEmpty)
    }

    @Test func leakDetectedListsAtMostFiveValues() {
        let details = (1...7).map { "value-\($0)" }
        let message = SnapshotError.leakDetected(details: details).localizedDescription
        #expect(message.contains("7 values"))
        #expect(message.contains("value-5"))
        #expect(!message.contains("value-6"))
        #expect(message.contains("2 more values"))
    }
}
