// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TransmissionCore

/// The Add Torrent sheet's file selection: a filterable tree of the
/// `.torrent`'s files with per-file and bulk wanted/priority controls. Owns
/// the tree, filter, selection and folder expansion; the sheet only owns the
/// files themselves.
struct AddTorrentFilesSection: View {
    @Binding var addFiles: [TorrentAddFile]

    @State private var fileFilter = ""
    /// Built only when the file set or filter changes, so toggling a checkbox or
    /// changing a priority doesn't rebuild the tree and collapse its folders.
    @State private var fileTree: [AddTorrentFileNode] = []
    /// Flat lookup for selection expansion, rebuilt with the tree instead of
    /// walking the forest on every body pass.
    @State private var fileNodeByID: [String: AddTorrentFileNode] = [:]
    /// Every folder starts expanded; collapsing one only affects this session
    /// until the file or filter changes again.
    @State private var expandedFolderIDs: Set<String> = []
    /// Native list selection. Folder IDs expand to their descendant files when
    /// a bulk action runs, so selecting a directory changes its files too.
    @State private var selectedNodeIDs: Set<String> = []
    /// Persisted so collapsing the file list once keeps it collapsed.
    @AppStorage(PreferenceKeys.addTorrentFilesExpanded) private var filesExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    filesExpanded.toggle()
                    if !filesExpanded { clearFileSelection() }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(filesExpanded ? 90 : 0))
                    AddTorrentSectionLabel(title: .Sheets.addTorrentFilesSectionTitle, systemImage: "doc.on.doc")
                    Spacer()
                    Text(selectionSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(filesExpanded ? .Sheets.addTorrentFilesHideLabel : .Sheets.addTorrentFilesShowLabel)
            .accessibilityValue(
                filesExpanded ? .Sheets.addTorrentFilesExpandedValue : .Sheets.addTorrentFilesCollapsedValue
            )
            .help(filesExpanded ? .Sheets.addTorrentFilesHideHelp : .Sheets.addTorrentFilesShowHelp)

            if filesExpanded {
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        fileFilterField
                        HStack(spacing: 6) {
                            Button(.Sheets.addTorrentFilesDownloadAllButton) { setAllWanted(true) }
                            Divider().frame(height: 12)
                            Button(.Sheets.addTorrentFilesDownloadNoneButton) { setAllWanted(false) }
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                    }

                    if !selectedTargetFileIndices.isEmpty {
                        fileBulkActions
                    }

                    if filteredFileIndices.isEmpty {
                        Text(.Sheets.addTorrentFilesNoFilterMatches)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                    } else {
                        fileList
                    }
                }
                .padding(8)
                .background(InsetCardBackground())
                .onChange(of: fileFilter) { _, _ in
                    rebuildTree()
                    selectedNodeIDs.removeAll()
                }

                if !addFiles.isEmpty, wantedFiles.isEmpty {
                    Text(.Sheets.addTorrentFilesNoneSelectedWarning)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        // A different `.torrent` brings a different file set; checkbox and
        // priority edits keep the paths, so they don't reset the tree.
        .onChange(of: addFiles.map(\.pathString), initial: true) { _, _ in
            fileFilter = ""
            clearFileSelection()
            rebuildTree()
        }
    }

    private var fileList: some View {
        List(selection: $selectedNodeIDs) {
            ForEach(visibleRows) { row in
                fileNodeRow(row.node, depth: row.depth)
                    .tag(row.node.id)
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
                    .contextMenu { fileContextMenu(for: row.node) }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .focusEffectDisabled()
        .environment(\.defaultMinListRowHeight, addFileRowHeight)
        .frame(height: filesListHeight)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    /// When another `.torrent` is picked, SwiftUI renders the old rows against
    /// the new files once before `onChange` rebuilds the tree, so a node's
    /// indices can be past the end. Such a row draws nothing for that pass.
    @ViewBuilder
    private func fileNodeRow(_ node: AddTorrentFileNode, depth: Int) -> some View {
        if node.fileIndices.allSatisfy(addFiles.indices.contains) {
            currentFileNodeRow(node, depth: depth)
        }
    }

    private func currentFileNodeRow(_ node: AddTorrentFileNode, depth: Int) -> some View {
        Group {
            switch node.kind {
            case .file(let index):
                AddTorrentFileRow(
                    file: fileBinding(at: index),
                    name: node.name,
                    isSelected: selectedNodeIDs.contains(node.id))
            case .folder:
                let wantedCount = node.fileIndices.filter { addFiles[$0].wanted }.count
                AddTorrentFolderRow(
                    name: node.name,
                    size: node.fileIndices.reduce(0) { $0 + addFiles[$1].length },
                    allWanted: wantedCount == node.fileIndices.count,
                    anyWanted: wantedCount > 0,
                    choice: folderPriorityChoice(node),
                    isExpanded: expandedFolderIDs.contains(node.id),
                    isSelected: selectedNodeIDs.contains(node.id),
                    onToggleExpansion: { toggleFolder(node) },
                    onToggle: {
                        let allWanted = node.fileIndices.allSatisfy { addFiles[$0].wanted }
                        setWanted(!allWanted, for: Set(node.fileIndices))
                    },
                    onPriority: { applyPriority($0, to: Set(node.fileIndices)) })
            }
        }
        .padding(.leading, CGFloat(depth) * 16)
    }

    /// Unlike `$addFiles[index]`, safe to read after the list has shrunk: a row
    /// on its way out can still evaluate its binding.
    private func fileBinding(at index: Int) -> Binding<TorrentAddFile> {
        let current = addFiles[index]
        return Binding {
            addFiles.indices.contains(index) ? addFiles[index] : current
        } set: { file in
            guard addFiles.indices.contains(index) else { return }
            addFiles[index] = file
        }
    }

    /// Flattens the tree to the rows currently visible. We keep this instead of
    /// `OutlineGroup` so every folder can start expanded and the chevron sits
    /// where the row wants it.
    private var visibleRows: [VisibleFileRow] {
        var rows: [VisibleFileRow] = []
        func visit(_ nodes: [AddTorrentFileNode], depth: Int) {
            for node in nodes {
                rows.append(VisibleFileRow(node: node, depth: depth))
                if node.isFolder, expandedFolderIDs.contains(node.id), let children = node.children {
                    visit(children, depth: depth + 1)
                }
            }
        }
        visit(fileTree, depth: 0)
        return rows
    }

    private func toggleFolder(_ node: AddTorrentFileNode) {
        withAnimation(.snappy(duration: 0.15)) {
            if expandedFolderIDs.contains(node.id) {
                expandedFolderIDs.remove(node.id)
                selectedNodeIDs.subtract(Set(node.children?.flatMap(\.nodeIDs) ?? []))
            } else {
                expandedFolderIDs.insert(node.id)
            }
        }
    }

    /// A folder's priority chip is uniform only when every descendant is wanted
    /// with the same priority. Some/varies shows the mixed state; all skipped
    /// shows Skip.
    private func folderPriorityChoice(_ node: AddTorrentFileNode) -> FilePriorityChoice? {
        let members = node.fileIndices.map { addFiles[$0] }
        if members.allSatisfy({ !$0.wanted }) { return .skip }
        guard members.allSatisfy(\.wanted), let first = members.first else { return nil }
        return members.allSatisfy { $0.priority == first.priority }
            ? FilePriorityChoice(wanted: true, priority: first.priority)
            : nil
    }

    /// Bulk actions for the highlighted rows. Appears only while rows are
    /// selected, so the checkbox and priority are the primary per-file controls.
    private var fileBulkActions: some View {
        HStack(spacing: 8) {
            Text(.Sheets.addTorrentFilesSelectedCount(count: selectedTargetFileIndices.count))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 6) {
                Button(.Sheets.addTorrentFilesDownloadSelectedButton) {
                    setWanted(true, for: selectedTargetFileIndices)
                }
                Divider().frame(height: 12)
                Button(.Sheets.addTorrentFilesSkipSelectedButton) { setWanted(false, for: selectedTargetFileIndices) }
                Menu(.Sheets.addTorrentFilesPriorityMenu) {
                    priorityMenuItems(ids: selectedTargetFileIndices)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            Button {
                clearFileSelection()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(.Sheets.addTorrentFilesClearSelectionLabel)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.accentColor.opacity(0.12))
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    @ViewBuilder
    private func priorityMenuItems(ids: Set<Int>) -> some View {
        ForEach(FilePriorityChoice.allCases, id: \.self) { choice in
            Button {
                applyPriority(choice, to: ids)
            } label: {
                Label(choice.displayLabel, systemImage: choice.systemImage)
            }
        }
    }

    @ViewBuilder
    private func fileContextMenu(for node: AddTorrentFileNode) -> some View {
        // Right-clicking a selected row acts on the whole selection; right-clicking
        // an unselected row acts on that row. Folder rows cover their descendants.
        let ids =
            selectedNodeIDs.contains(node.id)
            ? selectedTargetFileIndices : Set(node.fileIndices)
        Button(.Sheets.addTorrentFilesDownloadSelectedButton) { setWanted(true, for: ids) }
        Button(.Sheets.addTorrentFilesSkipSelectedButton) { setWanted(false, for: ids) }
        Divider()
        Menu(.Sheets.addTorrentFilesPriorityMenu) {
            priorityMenuItems(ids: ids)
        }
    }

    /// The system search field, with a clear button beside it: the stock
    /// rounded field has no clear affordance on macOS.
    private var fileFilterField: some View {
        HStack(spacing: 4) {
            TextField(.Sheets.addTorrentFilesFilterPlaceholder, text: $fileFilter)
                .textFieldStyle(.roundedBorder)
            if !fileFilter.isEmpty {
                Button {
                    fileFilter = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(.Sheets.addTorrentFilesClearFilterLabel)
            }
        }
    }

    private func rebuildTree() {
        let tree = AddTorrentFileNode.tree(from: filteredFileIndices.map { addFiles[$0] })
        fileTree = tree
        fileNodeByID = Self.nodeMap(from: tree)
        expandedFolderIDs = Set(tree.flatMap(\.folderIDs))
    }

    private static func nodeMap(
        from nodes: [AddTorrentFileNode]
    ) -> [String: AddTorrentFileNode] {
        var result: [String: AddTorrentFileNode] = [:]
        func visit(_ nodes: [AddTorrentFileNode]) {
            for node in nodes {
                result[node.id] = node
                if let children = node.children { visit(children) }
            }
        }
        visit(nodes)
        return result
    }

    private var filteredFileIndices: [Int] {
        let query = fileFilter.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return Array(addFiles.indices) }
        return addFiles.indices.filter {
            addFiles[$0].pathString.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedTargetFileIndices: Set<Int> {
        selectedNodeIDs.reduce(into: Set<Int>()) { result, id in
            if let node = fileNodeByID[id] {
                result.formUnion(node.fileIndices)
            }
        }
    }

    private var filesListHeight: CGFloat {
        let rows = min(max(visibleRows.count, 5), 8)
        return CGFloat(rows) * addFileRowHeight
    }

    private var wantedFiles: [TorrentAddFile] {
        addFiles.filter(\.wanted)
    }

    private var selectionSummary: String {
        let size = ColumnFormatters.humanizedSize(wantedFiles.reduce(0) { $0 + $1.length })
        return String(
            localized: .Sheets.addTorrentFilesSummary(wanted: wantedFiles.count, total: addFiles.count, size: size))
    }

    private func setAllWanted(_ wanted: Bool) {
        for index in addFiles.indices {
            addFiles[index].wanted = wanted
        }
    }

    private func clearFileSelection() {
        selectedNodeIDs.removeAll()
    }

    private func setWanted(_ wanted: Bool, for ids: Set<Int>) {
        for index in ids where addFiles.indices.contains(index) {
            addFiles[index].wanted = wanted
        }
    }

    private func applyPriority(_ choice: FilePriorityChoice, to ids: Set<Int>) {
        for index in ids where addFiles.indices.contains(index) {
            if let priority = choice.priority {
                addFiles[index].wanted = true
                addFiles[index].priority = priority
            } else {
                addFiles[index].wanted = false
            }
        }
    }
}

/// Shared inset-card surface for the Add Torrent sheet: one system fill and
/// the system separator, so every box matches in light and dark mode.
struct InsetCardBackground: View {
    var cornerRadius: CGFloat = 8

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.quaternary)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor)))
    }
}

/// A section heading in the Add Torrent sheet.
struct AddTorrentSectionLabel: View {
    let title: LocalizedStringResource
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
    }
}
