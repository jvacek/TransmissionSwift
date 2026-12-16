// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import TransmissionCore

@testable import TransmissionSwift

@Suite("AddTorrentFilesSection")
@MainActor
struct AddTorrentFilesSectionTests {
    @Observable
    final class Model {
        var files: [TorrentAddFile]
        init(files: [TorrentAddFile]) { self.files = files }
    }

    struct Host: View {
        @Bindable var model: Model
        var body: some View { AddTorrentFilesSection(addFiles: $model.files) }
    }

    private func files(_ count: Int, folder: String? = nil) -> [TorrentAddFile] {
        (0..<count).map {
            TorrentAddFile(index: $0, path: [folder, "File \($0).mkv"].compactMap(\.self), length: 1)
        }
    }

    /// Picking another `.torrent` with fewer files renders the old rows once
    /// more before the tree is rebuilt. Their indices are past the end of the
    /// new list, which trapped (TRANSMISSIONSWIFT-4B). A regression crashes
    /// the test process rather than failing an expectation.
    @Test(arguments: [nil, "Season 01"])
    func replacingWithFewerFilesKeepsRendering(folder: String?) async throws {
        let key = PreferenceKeys.addTorrentFilesExpanded
        let saved = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.set(true, forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }

        let model = Model(files: files(8, folder: folder))
        let hostingView = NSHostingView(rootView: Host(model: model))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 400),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hostingView
        window.orderFront(nil)
        defer { window.close() }
        try await settle(hostingView)

        model.files = files(2)
        try await settle(hostingView)

        #expect(model.files.count == 2)
    }

    private func settle(_ view: NSView) async throws {
        for _ in 0..<5 {
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}
