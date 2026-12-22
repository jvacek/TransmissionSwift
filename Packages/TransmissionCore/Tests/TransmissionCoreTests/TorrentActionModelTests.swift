// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import TransmissionTestSupport
import os

@testable import TransmissionCore

/// Direct tests for `TorrentActionModel` against the mock service: simple
/// actions, the staged remove confirmation, labels and rename.
@Suite("TorrentActionModel")
@MainActor
struct TorrentActionModelTests {
    private func make() async throws -> (TorrentActionModel, TorrentListModel, MockTorrentService) {
        let service = MockTorrentService()
        let list = TorrentListModel()
        list.setTorrents(try await service.torrents())
        let inspector = InspectorModel(list: list)
        let actions = TorrentActionModel(list: list, inspector: inspector)
        actions.connect(mutations: service)
        return (actions, list, service)
    }

    /// Actions over the mock with the fixtures' paused torrent made complete or
    /// incomplete, plus that torrent's id.
    private func makeWithPausedTorrent(
        complete: Bool
    ) async throws -> (TorrentActionModel, MockTorrentService, Torrent.ID) {
        var torrents = MockFixtures.torrents()
        let index = try #require(torrents.firstIndex { $0.isStopped })
        torrents[index].progress = complete ? 1 : 0.34
        torrents[index].leftUntilDone = complete ? 0 : 1_024
        let service = MockTorrentService(initial: torrents)
        let list = TorrentListModel()
        list.setTorrents(torrents)
        let actions = TorrentActionModel(list: list, inspector: InspectorModel(list: list))
        actions.connect(mutations: service)
        return (actions, service, torrents[index].id)
    }

    @Test("wanting a file resumes a complete stopped torrent")
    func wantingFileResumesCompleteStoppedTorrent() async throws {
        let (actions, service, id) = try await makeWithPausedTorrent(complete: true)

        await actions.setFilesWanted(id, fileIDs: [0], wanted: true)

        let updated = try await service.torrents().first { $0.id == id }
        #expect(updated?.isStopped == false)
    }

    @Test("skipping a file leaves a complete stopped torrent stopped")
    func skippingFileLeavesTorrentStopped() async throws {
        let (actions, service, id) = try await makeWithPausedTorrent(complete: true)

        await actions.setFilesWanted(id, fileIDs: [0], wanted: false)

        let updated = try await service.torrents().first { $0.id == id }
        #expect(updated?.isStopped == true)
    }

    @Test("wanting a file leaves a paused incomplete torrent paused")
    func wantingFileKeepsIncompletePausedTorrentPaused() async throws {
        let (actions, service, id) = try await makeWithPausedTorrent(complete: false)

        await actions.setFilesWanted(id, fileIDs: [0], wanted: true)

        let updated = try await service.torrents().first { $0.id == id }
        #expect(updated?.isStopped == true)
    }

    @Test("a failed resume is reported and still refreshes the inspector's files")
    func failedResumeStillRefreshesFiles() async throws {
        var torrents = MockFixtures.torrents()
        let index = try #require(torrents.firstIndex { $0.isStopped })
        let id = torrents[index].id
        let fileID = try #require(torrents[index].files.first?.id)
        torrents[index].leftUntilDone = 0
        torrents[index].files[0].wanted = false
        let service = MockTorrentService(initial: torrents)
        await service.setStartError(URLError(.timedOut))
        let list = TorrentListModel()
        list.setTorrents(torrents)
        list.selectedTorrentIDs = [id]
        let inspector = InspectorModel(list: list)
        inspector.connect(reading: service)
        await inspector.fetch(for: id)
        try #require(inspector.detail?.files.first?.wanted == false)
        let actions = TorrentActionModel(list: list, inspector: inspector)
        actions.connect(mutations: service)
        var errors: [ActionError] = []
        actions.onError = { errors.append($0) }

        await actions.setFilesWanted(id, fileIDs: [fileID], wanted: true)

        #expect(errors.count == 1)
        #expect(inspector.detail?.files.first?.wanted == true)
        #expect(inspector.detail?.isStopped == true)
    }

    @Test("start resumes a paused torrent through the service")
    func start() async throws {
        let (actions, _, service) = try await make()
        let paused = try #require(try await service.torrents().first { $0.status == .paused })

        await actions.start([paused.id])

        let updated = try await service.torrents().first { $0.id == paused.id }
        #expect(updated?.status != .paused)
    }

    @Test("remove prunes the removed ids from the selection")
    func removePrunesSelection() async throws {
        let (actions, list, _) = try await make()
        let id = list.torrents[0].id
        list.selectedTorrentIDs = [id]

        await actions.remove([id])

        #expect(list.selectedTorrentIDs.isEmpty)
    }

    private struct RemoveFailed: Error {}

    @Test("a failed removal keeps the selection and the torrent")
    func removeFailureKeepsSelection() async throws {
        let (actions, list, service) = try await make()
        let id = list.torrents[0].id
        list.selectedTorrentIDs = [id]
        await service.setRemoveError(RemoveFailed())

        await actions.remove([id])

        // The daemon never removed it, so the user's selection must survive.
        #expect(list.selectedTorrentIDs == [id])
        #expect(list.torrents.contains { $0.id == id })
    }

    @Test("requestRemove stages a confirmation when asked, and cancel clears it")
    func requestRemoveStages() async throws {
        let (actions, list, _) = try await make()
        let id = list.torrents[0].id

        actions.requestRemove([id], confirm: true)

        #expect(actions.pendingRemoval?.ids == [id])

        actions.cancelPendingRemoval()
        #expect(actions.pendingRemoval == nil)
    }

    @Test("setLabels replaces the label set through the service")
    func setLabels() async throws {
        let (actions, list, service) = try await make()
        let id = list.torrents[0].id

        try await actions.setLabels([id], labels: ["Alpha", "Beta"])

        let updated = try await service.torrents().first { $0.id == id }
        #expect(updated?.labels == ["Alpha", "Beta"])
    }

    @Test("renameTorrent renames the torrent root through the service")
    func rename() async throws {
        let (actions, list, service) = try await make()
        let id = list.torrents[0].id

        try await actions.renameTorrent(id, newName: "Renamed")

        let updated = try await service.torrents().first { $0.id == id }
        #expect(updated?.name == "Renamed")
    }

    @Test("add without a connected daemon throws a not-connected error")
    func addWithoutConnection() async {
        let list = TorrentListModel()
        let actions = TorrentActionModel(list: list, inspector: InspectorModel(list: list))

        let error = await #expect(throws: ActionError.self) {
            try await actions.add(
                fileURL: nil, linkURL: "magnet:?xt=urn:btih:abc", destination: "",
                labels: [], priority: .normal, startWhenAdded: true)
        }

        guard case .underlying(let underlying) = error else {
            Issue.record("Expected .underlying, got \(String(describing: error))")
            return
        }
        #expect(underlying as? TorrentAddError == .notConnected)
    }

    @Test("reportingFailure sends a thrown error to onError")
    func reportingFailure() async {
        let list = TorrentListModel()
        let actions = TorrentActionModel(list: list, inspector: InspectorModel(list: list))
        let captured = OSAllocatedUnfairLock<ActionError?>(initialState: nil)
        actions.onError = { error in captured.withLock { $0 = error } }

        await actions.reportingFailure {
            try await actions.renameTorrent(1, newName: "x")
        }

        let error = captured.withLock { $0 }
        guard case .notConnected = error else {
            Issue.record("Expected .notConnected, got \(String(describing: error))")
            return
        }
    }
}
