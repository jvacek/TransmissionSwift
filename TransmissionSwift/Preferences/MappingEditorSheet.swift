// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Observation
import SwiftUI
import TransmissionCore
import UniformTypeIdentifiers

struct MappingEditorSheet: View {
    /// The live field state for this session.
    @Bindable var model: MappingEditorModel
    /// Dismisses the sheet (nils out the presenting item), on Cancel and
    /// after a successful save.
    let onDismiss: () -> Void
    let sampleServer: ServerProfile
    let sampleTorrent: Torrent?
    let sampleDownloadDir: String?
    /// The sample server's stored Keychain password, used by Test. Resolved on
    /// demand so the Keychain isn't read during view rendering.
    let resolveSamplePassword: () -> String
    /// Returns an error message when persistence fails; the sheet stays open so
    /// the edit is not lost.
    let onSave: (OpenMapping) -> String?
    /// Only set when editing a saved mapping.
    var onDuplicate: (() -> Void)? = nil
    var onRemove: (() -> Void)? = nil

    @FocusState private var templateFocused: Bool
    /// Whether the placeholder reference popover is visible.
    @State private var showPlaceholderHelp = false
    /// Whether the save-time "allow file access?" alert is visible.
    @State private var showAccessAlert = false
    @State private var saveError: String?
    /// Candidate apps for the current scheme, and the scheme's default handler.
    /// Both come from LaunchServices, so they are resolved once per scheme (or
    /// chosen app) instead of on every body pass.
    @State private var handlerAppsCache: [HandlerApp] = []
    @State private var defaultHandlerBundleIDCache: String?

    private struct HandlerRefreshKey: Hashable {
        let scheme: String?
        let selectedBundleID: String?
    }

    private var handlerRefreshKey: HandlerRefreshKey {
        HandlerRefreshKey(scheme: templateScheme, selectedBundleID: model.applicationBundleID)
    }

    /// The torrent the preview + Test act on. Prefers the real torrent passed
    /// in (inspector selection, else first in the list); when there are none,
    /// substitutes the placeholders with their literal names so the preview
    /// still shows the URL shape.
    private var previewTorrent: Torrent {
        if let sampleTorrent { return sampleTorrent }
        // A placeholder so the preview URL renders when no torrent is selected.
        // Built inline rather than reusing a test fixture: the mocks are
        // Debug-only and product code must not reference them.
        return Torrent(
            id: -1,
            name: "name",
            hash: "",
            size: 0,
            status: .downloading,
            progress: 0,
            primaryTracker: "",
            downloadFolder: "/folder",
            addedAt: Date(),
            pieces: 0,
            pieceSize: 0,
            havePieces: 0)
    }

    private var previewURL: URL? {
        MappingTemplate.expand(
            maskedTemplate,
            torrent: previewTorrent,
            server: sampleServer,
            // Password placeholders are masked with readable tokens below, so a
            // real password never reaches the preview (and a stored-only secret
            // isn't read during rendering).
            password: "",
            // Fall back to the literal placeholder name so the preview stays
            // legible when the daemon's default download dir is unknown.
            defaultDownloadDirectory: sampleDownloadDir ?? "download-dir")
    }

    /// `{password}` / `{password-encoded}` are swapped for `<password>` /
    /// `<encoded-password>` so the preview shows exactly where each lands —
    /// more informative than a shared `xxxx` mask, and still no real secret.
    private var maskedTemplate: String {
        model.template
            .replacingOccurrences(of: "{password-encoded}", with: "<encoded-password>")
            .replacingOccurrences(of: "{password}", with: "<password>")
    }

    /// `previewURL` percent-encodes the angle brackets in the password tokens
    /// (`%3C`/`%3E`); undo that just for those tokens so the preview reads as
    /// `<password>` / `<encoded-password>`.
    private var previewDisplayString: String? {
        guard let url = previewURL else { return nil }
        return
            url.absoluteString
            .replacingOccurrences(of: "%3Cencoded-password%3E", with: "<encoded-password>")
            .replacingOccurrences(of: "%3Cpassword%3E", with: "<password>")
    }

    /// The URL the Test button actually opens, using the effective password
    /// (typed field, else the stored Keychain secret).
    private var testURL: URL? {
        MappingTemplate.expand(
            model.template,
            torrent: previewTorrent,
            server: sampleServer,
            password: resolveSamplePassword(),
            defaultDownloadDirectory: sampleDownloadDir ?? "download-dir")
    }

    /// Resolves the LaunchServices lookups once per scheme, off the body path.
    private func refreshHandlerCache() {
        handlerAppsCache = HandlerAppResolver.apps(
            for: previewURL ?? templateScheme.flatMap { URL(string: "\($0)://probe") },
            selected: model.applicationBundleID)
        defaultHandlerBundleIDCache = templateScheme.flatMap(HandlerAppResolver.defaultHandler(forScheme:))
    }

    private var templateScheme: String? {
        HandlerAppResolver.scheme(ofTemplate: model.template)
    }

    /// Warns when the template embeds credentials (`{password}` /
    /// `{password-encoded}`) and Safari — explicitly chosen or the scheme's
    /// default handler — would open it. Safari mishandles basic auth in URLs
    /// (it re-prompts for credentials instead of using the embedded ones).
    private var safariBasicAuthWarning: String? {
        guard
            model.template.contains("{password}")
                || model.template.contains("{password-encoded}")
        else { return nil }
        let effectiveBundleID = model.applicationBundleID ?? defaultHandlerBundleIDCache
        guard effectiveBundleID == "com.apple.Safari" else { return nil }
        return String(localized: .Preferences.mappingEditorSafariAuthWarning)
    }

    private var trimmedName: String {
        model.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedTemplate: String {
        model.template.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !trimmedTemplate.isEmpty && previewURL != nil && model.scope.targetsAnyServer && isDirty
    }

    private var editedMapping: OpenMapping {
        OpenMapping(
            id: model.existing?.id ?? UUID(),
            name: trimmedName,
            template: trimmedTemplate,
            action: model.action,
            applicationBundleID: model.applicationBundleID,
            scope: model.scope,
            accessBookmarks: model.accessBookmarks)
    }

    private var isDirty: Bool {
        model.existing.map { $0 != editedMapping } ?? true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(model.existing == nil ? .Preferences.mappingEditorAddTitle : .Preferences.mappingEditorEditTitle)
                .font(.headline)

            TextField(
                .Preferences.mappingEditorNameField, text: $model.name,
                prompt: Text(.Preferences.mappingEditorExamplePlaceholder(example: "Finder"))
            )
            .textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 6) {
                TextField(
                    .Preferences.mappingEditorTemplateField,
                    text: $model.template,
                    prompt: Text(
                        .Preferences.mappingEditorExamplePlaceholder(example: "file:///Volumes/transmission/{folder}"))
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .focused($templateFocused)

                HStack(spacing: 12) {
                    Menu {
                        ForEach(OpenMappingPlaceholders.presets, id: \.template) { preset in
                            Button {
                                applyPreset(preset)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(preset.label)
                                    Text(preset.explanation)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } label: {
                        Text(.Preferences.mappingEditorPresetsMenu)
                    }
                    .controlSize(.small)

                    Menu(.Preferences.mappingEditorInsertPlaceholderMenu) {
                        ForEach(Array(OpenMappingPlaceholders.groups.enumerated()), id: \.element.id) {
                            index, group in
                            if index > 0 { Divider() }
                            Text(group.title)
                            ForEach(group.items) { item in
                                Button(item.token) { insertPlaceholder(item.token) }
                                    .help(Text(item.summary))
                            }
                        }
                    }
                    .controlSize(.small)

                    Button {
                        showPlaceholderHelp.toggle()
                    } label: {
                        Image(systemName: "questionmark.circle")
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help(.Preferences.mappingEditorPlaceholderReferenceHelp)
                    .popover(isPresented: $showPlaceholderHelp, arrowEdge: .top) {
                        PlaceholderReferenceView(groups: OpenMappingPlaceholders.groups)
                    }

                    Spacer()
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(.Preferences.mappingEditorPreviewCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(.Preferences.mappingEditorPreviewTestButton) { test() }
                        // previewURL is password-free and already computed for the
                        // preview text, so this does not read the Keychain.
                        .disabled(trimmedTemplate.isEmpty || previewURL == nil)
                        .controlSize(.small)
                        .help(.Preferences.mappingEditorPreviewTestHelp)
                }
                if let url = previewURL {
                    Text(previewDisplayString ?? url.absoluteString)
                        .font(.caption)
                        .monospaced()
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                } else if trimmedTemplate.isEmpty {
                    Text(.Preferences.mappingEditorPreviewEmptyMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    let schemeExample = "https://"
                    Text(
                        .Preferences.mappingEditorPreviewInvalidError(
                            scheme: schemeExample, token: OpenMappingPlaceholders.Token.host)
                    )
                    .font(.caption)
                    .foregroundStyle(.red)
                }
                if let message = model.testMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(model.testFailed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Text(.Preferences.mappingEditorActionLabel)
                Spacer()
                Picker(.Preferences.mappingEditorActionLabel, selection: $model.action) {
                    Text(.Preferences.mappingEditorActionFinder).tag(OpenMappingAction.finder)
                    Text(.Preferences.mappingEditorActionOpen).tag(OpenMappingAction.open)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .help(
                    .Preferences.mappingEditorActionHelp
                )
            }

            if model.action == .open {
                HStack {
                    Text(.Preferences.mappingEditorOpenWithLabel)
                    Spacer()
                    Picker(.Preferences.mappingEditorOpenWithLabel, selection: $model.applicationBundleID) {
                        Text(.Preferences.mappingEditorOpenWithSystemDefault).tag(String?.none)
                        if !handlerAppsCache.isEmpty {
                            Divider()
                            ForEach(handlerAppsCache) { app in
                                Text(app.name).tag(Optional(app.bundleID))
                            }
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .help(.Preferences.mappingEditorOpenWithHelp)
                    Button(.Preferences.mappingEditorChooseAppButton) { chooseApp() }
                        .controlSize(.small)
                }
                if model.action == .open && templateScheme == "file" {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(.Preferences.mappingEditorFileAccessCaption)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            let paths = model.accessGrantedPaths
                            if paths.isEmpty {
                                Text(.Preferences.mappingEditorFileAccessMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(paths, id: \.self) { path in
                                    Text(.Preferences.mappingEditorFileAccessGrantedPath(path: path))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        Spacer()
                        Button(
                            model.accessBookmarks.isEmpty
                                ? .Preferences.mappingEditorFileAccessPreapproveButton
                                : .Preferences.mappingEditorFileAccessAddButton
                        ) {
                            chooseAccessFolder()
                        }
                        .controlSize(.small)
                    }
                }
            }

            MappingScopePicker(scope: $model.scope)

            if let warning = safariBasicAuthWarning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let saveError {
                Text(saveError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SheetButtonRow(
                model.existing == nil ? .Preferences.mappingEditorAddButton : .Preferences.mappingEditorSaveButton,
                canConfirm: canSave,
                onCancel: onDismiss,
                onConfirm: save
            ) {
                EditorSheetActions(
                    isDirty: isDirty,
                    duplicateHelp: .Preferences.mappingEditorDuplicateHelp,
                    removalTitle: .Preferences.mappingsPrefsRemoveConfirmTitle,
                    removalMessage: MappingsPrefsPane.removalMessage(
                        for: model.existing?.name ?? model.name),
                    onDuplicate: onDuplicate,
                    onRemove: onRemove)
            }
        }
        .padding(20)
        .frame(width: 460)
        .task(id: handlerRefreshKey) {
            refreshHandlerCache()
        }
        .alert(.Preferences.mappingEditorAccessAlertTitle, isPresented: $showAccessAlert) {
            Button(.Preferences.mappingEditorAccessAlertPreapproveButton) {
                chooseAccessFolder { stored in
                    if stored { commitSave() }
                }
            }
            Button(.Preferences.mappingEditorAccessAlertSkipButton) {
                commitSave()
            }
            Button(.Preferences.mappingEditorAccessAlertCancelButton, role: .cancel) {}
        } message: {
            Text(accessPromptMessage)
        }
    }

    private func applyPreset(
        _ preset: MappingPreset
    ) {
        if trimmedName.isEmpty {
            model.name = preset.defaultName
        }
        model.template = preset.template
        model.action = preset.action
        // A preset changes the scheme, so the previously picked app may no
        // longer be a candidate — fall back to the system default.
        model.applicationBundleID = nil
        model.resetTestState()
    }

    private func insertPlaceholder(_ placeholder: String) {
        model.resetTestState()
        // Insert at the text caret when the template field is the first
        // responder; fall back to appending otherwise.
        if templateFocused, let editor = NSApp.keyWindow?.firstResponder as? NSTextView {
            editor.insertText(placeholder, replacementRange: editor.selectedRange())
            model.template = editor.string
        } else {
            model.template += placeholder
        }
    }

    /// Lets the user pick any installed app (e.g. Chrome) even when automatic
    /// scheme detection found no candidates. User-selected file access
    /// (ENABLE_USER_SELECTED_FILES) covers reading the app's bundle ID.
    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = String(localized: .Preferences.mappingEditorChooseAppPanelTitle)
        panel.prompt = String(localized: .Preferences.mappingEditorChooseAppPanelPrompt)
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.begin { response in
            guard response == .OK, let url = panel.url,
                let bundleID = Bundle(url: url)?.bundleIdentifier
            else { return }
            model.applicationBundleID = bundleID
            model.resetTestState()
        }
    }

    /// Lets the user pre-approve a folder for this mapping up-front (default
    /// download dir is the suggested starting point). Creating the bookmark
    /// must go through the powerbox panel — a path the app can't reach yet has
    /// no bookmark to record.
    /// `completion` receives true only when a folder was chosen and its
    /// bookmark recorded.
    private func chooseAccessFolder(then completion: ((Bool) -> Void)? = nil) {
        let panel = NSOpenPanel()
        panel.title = String(localized: .Preferences.mappingEditorAccessPanelTitle)
        panel.message = String(localized: .Preferences.mappingEditorAccessPanelMessage(name: model.name))
        panel.prompt = String(localized: .Preferences.mappingEditorAccessPanelPrompt)
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if let dir = sampleDownloadDir, !dir.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: dir, isDirectory: true)
        }
        panel.begin { response in
            guard response == .OK, let url = panel.url else {
                completion?(false)
                return
            }
            do {
                let bookmark = try url.bookmarkData(
                    options: .withSecurityScope,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil)
                if !model.accessBookmarks.contains(bookmark) {
                    model.accessBookmarks.append(bookmark)
                }
                completion?(true)
            } catch {
                model.testMessage = String(
                    localized: .Preferences.mappingEditorAccessPanelSaveError(error: error.localizedDescription))
                model.testFailed = true
                completion?(false)
            }
        }
    }

    /// An `.open` mapping that targets local files has no permission yet — ask
    /// up-front (default download dir) instead of surprising the user at first
    /// use. `.finder` needs no bookmark, so it never prompts.
    private var shouldPromptForAccess: Bool {
        model.action == .open && templateScheme == "file" && model.accessBookmarks.isEmpty
    }

    private var accessPromptMessage: String {
        if let dir = sampleDownloadDir, !dir.isEmpty {
            return String(localized: .Preferences.mappingEditorAccessAlertMessageWithFolder(folder: dir))
        }
        return String(localized: .Preferences.mappingEditorAccessAlertMessage)
    }

    private func test() {
        model.resetTestState()
        guard let url = testURL else { return }
        switch model.action {
        case .finder:
            guard url.scheme == "file", FileManager.default.fileExists(atPath: url.path) else {
                model.testMessage = String(localized: .Preferences.mappingEditorTestNothingToReveal(path: url.path))
                model.testFailed = true
                return
            }
            MappingLauncher.revealInFinder(url)
            model.testMessage = String(localized: .Preferences.mappingEditorTestRevealed)
            model.testFailed = false
        case .open:
            let hasApp = !(model.applicationBundleID ?? "").isEmpty
            MappingLauncher.open(url: url, applicationBundleID: model.applicationBundleID) {
                outcome in
                switch outcome {
                case .opened:
                    model.testMessage = String(
                        localized: hasApp
                            ? .Preferences.mappingEditorTestOpened : .Preferences.mappingEditorTestOpenedInDefaultApp)
                    model.testFailed = false
                case .failed(let message):
                    model.testMessage = String(localized: .Preferences.mappingEditorTestOpenError(error: message))
                    model.testFailed = true
                }
            }
        }
    }

    private func save() {
        if shouldPromptForAccess {
            showAccessAlert = true
        } else {
            commitSave()
        }
    }

    private func commitSave() {
        saveError = nil
        if let message = onSave(editedMapping) {
            saveError = message
            return
        }
        onDismiss()
    }
}

#if DEBUG
#Preview("Edit Mapping") {
    MappingEditorSheet(
        model: MappingEditorModel(
            existing: OpenMapping(name: "Finder", template: "file:///Volumes/transmission/{folder}")),
        onDismiss: {},
        sampleServer: ServerProfile(label: "Home NAS", host: "nas.local"),
        sampleTorrent: nil,
        sampleDownloadDir: "/downloads",
        resolveSamplePassword: { "" },
        onSave: { _ in nil },
        onDuplicate: {},
        onRemove: {}
    )
    .environment(prefsPreviewProfileStore)
}
#endif
