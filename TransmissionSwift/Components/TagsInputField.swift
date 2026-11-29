// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import TransmissionCore

/// Tag chip input: a wrapping row of removable chips plus an inline text field
/// that commits on Return. Validation mirrors the daemon's `makeLabels` rules
/// (whitespace-stripped, non-empty, no commas) and dedupes case-sensitively —
/// the daemon stores labels as a deduped set.
///
/// Focusing the field shows an inline card of every existing tag (each with its
/// colour dot); typing narrows it to prefix matches. ↑/↓ move the highlight,
/// Return or a click applies the highlighted tag, and Return with no match
/// creates a new tag. Chips are colour-aware, matching the table pills.
struct TagsInputField: View {
    @Binding var tags: [String]
    var suggestions: [String] = []

    @Environment(TagColorStore.self) private var tagColors
    @State private var draft = ""
    @State private var highlightedIndex = 0
    @FocusState private var fieldFocused: Bool

    private var availableSuggestions: [String] {
        suggestions.filter { !tags.contains($0) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var draftIsEmpty: Bool {
        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Prefix matches for the current draft, or ALL existing tags when the
    /// draft is empty — focusing the field browses the known tag list.
    private var displayedSuggestions: [String] {
        guard !draftIsEmpty else { return availableSuggestions }
        let needle = draft.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return availableSuggestions.filter { $0.lowercased().hasPrefix(needle) }
    }

    var body: some View {
        fieldBox
            .popover(
                isPresented: Binding(
                    get: { fieldFocused && !displayedSuggestions.isEmpty },
                    set: { if !$0 { fieldFocused = false } }
                ),
                arrowEdge: .bottom
            ) {
                suggestionCard
            }
            .onChange(of: draft) { _, _ in highlightedIndex = 0 }
            .accessibilityElement(children: .contain)
    }

    /// One bordered box holding the committed chips (if any) above a
    /// full-width add-tag row. The text field must NOT live inside the
    /// `FlowLayout` — the wrapping layout starves it of width, which truncated
    /// the placeholder, wrapped the text on focus and hid the cursor.
    private var fieldBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        TagChip(tag: tag, color: tagColors.color(for: tag)) { remove(tag) }
                    }
                }
            }

            HStack(spacing: 6) {
                Button {
                    commit()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(draftIsEmpty ? Color.secondary : Color.accentColor)
                }
                .buttonStyle(.plain)
                .disabled(draftIsEmpty)
                .accessibilityLabel(.Components.tagsInputAddLabel)

                TextField(.Components.tagsInputAddPlaceholder, text: $draft)
                    .textFieldStyle(.plain)
                    .focused($fieldFocused)
                    .onSubmit(commit)
                    .onKeyPress(.upArrow) { moveHighlight(by: -1) }
                    .onKeyPress(.downArrow) { moveHighlight(by: 1) }
            }
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.secondary.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(fieldFocused ? Color.accentColor.opacity(0.6) : Color.secondary.opacity(0.2))
        )
        .contentShape(Rectangle())
        .onTapGesture { fieldFocused = true }
    }

    /// Suggestion list shown in a popover (floating above the sheet, ESC
    /// dismisses it). When the draft is empty it lists ALL existing tags (with
    /// a hint); as you type it narrows to prefix matches. Each row shows the
    /// tag's colour dot; the highlighted row (↑/↓) is tinted and shows a
    /// Return hint.
    private var suggestionCard: some View {
        let rows = displayedSuggestions
        let list = VStack(alignment: .leading, spacing: 0) {
            if draftIsEmpty {
                Text(.Components.tagsInputSuggestionsCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.top, 5)
                    .padding(.bottom, 3)
            }
            ForEach(Array(rows.enumerated()), id: \.element) { index, name in
                Button {
                    applySuggestion(name)
                } label: {
                    HStack(spacing: 6) {
                        TagColorDot(color: tagColors.color(for: name))
                        Text(name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                        if index == highlightedIndex {
                            Image(systemName: "return")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .background(
                        index == highlightedIndex
                            ? Color.accentColor.opacity(0.15)
                            : Color.clear
                    )
                }
                .buttonStyle(.plain)
            }
        }
        return Group {
            if rows.count > 6 {
                ScrollView {
                    list
                }
                .frame(maxHeight: 220)
            } else {
                list
            }
        }
        .padding(6)
        .frame(width: 280)
    }

    // MARK: - Editing

    private func applySuggestion(_ name: String) {
        guard !tags.contains(name) else { return }
        tags.append(name)
        draft = ""
        highlightedIndex = 0
    }

    private func moveHighlight(by delta: Int) -> KeyPress.Result {
        guard !displayedSuggestions.isEmpty else { return .ignored }
        let count = displayedSuggestions.count
        highlightedIndex = (highlightedIndex + delta + count) % count
        return .handled
    }

    private func commit() {
        // A highlighted suggestion wins (whether it's a filtered match or one
        // picked from the browsed full list); otherwise create a new tag from
        // the draft.
        if !displayedSuggestions.isEmpty {
            applySuggestion(displayedSuggestions[highlightedIndex])
            return
        }
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, !tags.contains(trimmed) {
            if trimmed.contains(",") {
                NSSound.beep()
            } else {
                tags.append(trimmed)
            }
        }
        draft = ""
    }

    private func remove(_ tag: String) {
        tags.removeAll { $0 == tag }
    }
}

private struct TagChip: View {
    let tag: String
    let color: TagColor?
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 3) {
            Text(tag)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(color?.pillForeground ?? .secondary)
            .accessibilityLabel(.Components.tagsInputRemoveLabel(name: tag))
        }
        .font(.callout)
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .padding(.vertical, 2)
        .foregroundStyle(color?.pillForeground ?? .primary)
        .modifier(TagCapsuleBackground(color: color))
        .accessibilityElement(children: .combine)
    }
}

/// Minimal wrapping layout for the chip + field row.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
