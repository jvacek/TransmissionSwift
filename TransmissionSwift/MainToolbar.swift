// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import TransmissionCore

/// The unified window toolbar. Items grouped by purpose with `ToolbarSpacer`
/// between groups — the macOS 26 Liquid Glass convention. No coloured buttons:
/// all action items stay monochrome; status colour appears only in rows and
/// the status bar.
///
/// The server switcher lives in `MainWindow` (as a separate `.toolbar` item):
/// reading a second store's environment here breaks `@ToolbarContentBuilder`
/// type inference.
/// Small `ToolbarContent` groups rather than one body: the macOS 26 compiler
/// gives up on a body this size ("extra argument in call" at whichever item
/// it reaches first).
struct MainToolbar: ToolbarContent {
    @Environment(TorrentStore.self) private var store

    var body: some ToolbarContent {
        AddToolbarGroup()
        ToolbarSpacer(.fixed)
        SelectionToolbarGroup()
        ToolbarSpacer(.flexible)
        SearchToolbarItem()
        ToolbarSpacer(.fixed)
        InspectorToggle(placement: .list)
    }
}

/// Group 1 — Add.
private struct AddToolbarGroup: ToolbarContent {
    @Environment(TorrentStore.self) private var store

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button(.App.toolbarAddButton, systemImage: "plus") {
                store.openAddSheet()
            }
            .disabled(!store.actionsEnabled)
            .help(.App.toolbarAddHelp)
            .accessibilityIdentifier("toolbar.add")
        }
        ToolbarItem(placement: .primaryAction) {
            Button(.App.toolbarAddLinkButton, systemImage: "link") {
                store.openAddSheet(mode: .link)
            }
            .disabled(!store.actionsEnabled)
            .help(.App.toolbarAddLinkHelp)
            .accessibilityIdentifier("toolbar.addLink")
        }
    }
}

/// Group 2 — actions on the selected torrents. Low visibility priority: on a
/// narrow window they move into the toolbar's overflow menu first, so an open
/// search field keeps its room.
private struct SelectionToolbarGroup: ToolbarContent {
    @Environment(TorrentStore.self) private var store

    private var selection: [Torrent.ID] { Array(store.list.selectedTorrentIDs) }

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button(.App.toolbarResumeButton, systemImage: "play.fill") {
                store.perform(.resume, ids: selection)
            }
            .disabled(!store.actionsEnabled || !store.list.selectionStartStop.canStart)
            .help(.App.toolbarResumeHelp)
            .accessibilityIdentifier("toolbar.resume")
        }
        .visibilityPriority(.low)
        ToolbarItem(placement: .primaryAction) {
            Button(.App.toolbarPauseButton, systemImage: "pause.fill") {
                store.perform(.pause, ids: selection)
            }
            .disabled(!store.actionsEnabled || !store.list.selectionStartStop.canStop)
            .help(.App.toolbarPauseHelp)
            .accessibilityIdentifier("toolbar.pause")
        }
        .visibilityPriority(.low)
        ToolbarItem(placement: .primaryAction) {
            Button(.App.toolbarRemoveButton, systemImage: "trash", role: .destructive) {
                store.perform(.remove, ids: selection)
            }
            .disabled(!store.actionsEnabled || store.list.selectedTorrentIDs.isEmpty)
            .help(.App.toolbarRemoveHelp)
            .accessibilityIdentifier("toolbar.remove")
        }
        .visibilityPriority(.low)
        ToolbarItem(placement: .primaryAction) {
            Button(.App.toolbarSetLocationButton, systemImage: "folder") {
                store.perform(.setLocation, ids: selection)
            }
            .disabled(!store.actionsEnabled || store.list.selectedTorrentIDs.isEmpty)
            .help(.App.toolbarSetLocationHelp)
            .accessibilityIdentifier("toolbar.setLocation")
        }
        .visibilityPriority(.low)
    }
}

/// Show/Hide Inspector. The list toolbar declares it while the inspector is
/// closed and the inspector column while it's open, so it sits above the
/// column as in Xcode. Both are declared on every layout and left empty when
/// they don't apply: a builder `if` that reads the environment fails the
/// macOS 26 compiler, and SwiftUI keeps a hidden inspector's items around.
struct InspectorToggle: ToolbarContent {
    enum Placement { case list, column }

    @Environment(TorrentStore.self) private var store
    let placement: Placement

    /// The list's copy shows while the inspector is closed, the column's
    /// while it's open.
    private var isDrawn: Bool {
        store.inspector.isVisible == (placement == .column)
    }

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            if isDrawn {
                // Same wording as the View menu item.
                let title: LocalizedStringResource =
                    placement == .column ? .App.menuViewHideInspector : .App.menuViewShowInspector
                Button(title, systemImage: "sidebar.right") {
                    store.inspector.isVisible.toggle()
                }
                .help(title)
                .accessibilityIdentifier("toolbar.inspector")
            }
        }
        .sharedBackgroundVisibility(isDrawn ? .automatic : .hidden)
    }
}

/// Search, in its own `ToolbarContent` for the same type-check reason as
/// `InspectorToggle`. High visibility priority: the field can't live in the
/// overflow menu, so without it an expanding field would just vanish.
private struct SearchToolbarItem: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) { ToolbarSearchField() }
            .visibilityPriority(.high)
    }
}

/// Finder-style search: a magnifier button that opens into a search field on
/// click or ⌘F, and closes again once editing ends with nothing typed.
///
/// Hand-rolled because `.searchable` always lands in the trailing toolbar
/// section, which is above the inspector while it's open, and macOS has no
/// collapsed search behaviour (`searchToolbarBehavior(.minimize)` is iOS-only).
private struct ToolbarSearchField: View {
    @Environment(TorrentStore.self) private var store
    @State private var expanded = false
    @State private var focusRequest = 0

    var body: some View {
        @Bindable var list = store.list
        Group {
            if expanded || !list.searchQuery.isEmpty {
                SearchFieldView(text: $list.searchQuery, focusRequest: focusRequest) {
                    if list.searchQuery.isEmpty { close() }
                }
                .frame(width: 220)
            } else {
                Button(.App.toolbarSearchButton, systemImage: "magnifyingglass") { open() }
                    .help(.App.toolbarSearchHelp)
                    .accessibilityIdentifier("toolbar.searchButton")
            }
        }
        .onChange(of: store.ui.searchFocusRequest) { open() }
    }

    private func open() {
        focusRequest += 1
        withAnimation(.smooth(duration: 0.2)) { expanded = true }
    }

    private func close() {
        withAnimation(.smooth(duration: 0.2)) { expanded = false }
    }
}

/// `NSSearchField`, because `@FocusState` doesn't reach into toolbar items:
/// focus goes through the window's first responder instead.
private struct SearchFieldView: NSViewRepresentable {
    @Binding var text: String
    /// Each change focuses the field.
    let focusRequest: Int
    let onEndEditing: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = String(localized: .App.toolbarSearchPlaceholder)
        field.sendsSearchStringImmediately = true
        field.delegate = context.coordinator
        field.setAccessibilityIdentifier("toolbar.search")
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.handledFocusRequest != focusRequest {
            context.coordinator.handledFocusRequest = focusRequest
            // Deferred: a freshly inserted field has no window yet.
            Task { @MainActor in field.window?.makeFirstResponder(field) }
        }
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: SearchFieldView
        var handledFocusRequest: Int?

        init(_ parent: SearchFieldView) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            parent.onEndEditing()
        }

        func control(
            _ control: NSControl, textView: NSTextView, doCommandBy selector: Selector
        ) -> Bool {
            guard selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
            // Escape clears the search and gives focus back to the window.
            parent.text = ""
            control.stringValue = ""
            control.window?.makeFirstResponder(nil)
            return true
        }
    }
}
