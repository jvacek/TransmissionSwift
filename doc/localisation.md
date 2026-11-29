# Localisation

How copy is stored, named and checked. The short rules are in `AGENTS.md`; this is the detail behind them. Decision record: `ARCHITECTURE.md`, 2026-11-29.

## How it works

- en-GB is the development language. Each app area has its own String Catalog: `TransmissionSwift/App.xcstrings`, `Components`, `Inspector`, `Intents`, `Preferences`, `Sheets`, `Support`, `TorrentList`. Pick the one for the directory the code lives in; `Services/` and other root-level code use `App`.
- Every key is semantic and manually managed (`"extractionState": "manual"`). Xcode generates a Swift symbol per key on `LocalizedStringResource`, namespaced by table: `addTorrent.files.summary` in `Sheets.xcstrings` becomes `.Sheets.addTorrentFilesSummary(wanted:total:size:)`.
- Code never passes English to a localising API. A literal in `Text("…")` compiles and shows English but never reaches a catalogue; `just check-strings` and CI catch it.
- `Localizable.xcstrings` holds only what App Intents extracts itself (the `parameterSummary`). Don't add keys to it.

## Adding a string

1. Add an entry to the area's catalogue, in Xcode's String Catalog editor (+ button) or in the JSON:

   ```json
   "setLocation.subtitle": {
     "comment": "Subtitle of the Set Location sheet: how many torrents the change applies to.",
     "extractionState": "manual",
     "localizations": {
       "en-GB": {
         "variations": {
           "plural": {
             "one": { "stringUnit": { "state": "translated", "value": "%1$(count)lld torrent selected" } },
             "other": { "stringUnit": { "state": "translated", "value": "%1$(count)lld torrents selected" } }
           }
         }
       }
     }
   }
   ```

2. Build, then use the symbol: `Text(.Sheets.setLocationSubtitle(count: ids.count))`. Autocomplete lists them after `.Sheets.`.
3. Run `just check-strings`.

The catalogues are committed in Python's `json.dumps(indent=2)` layout. Xcode's editor writes `"key" : value` instead, so the first edit in Xcode rewrites the whole file; commit that reformat on its own so the real change stays reviewable.

### Placeholders

- Name every placeholder, positionally: `%1$(name)@` for text, `%1$(count)lld` for integers. The name becomes the argument label.
- `%@` arguments are `String`. Format numbers, sizes, dates and durations with the platform (`FormatStyle`, `ColumnFormatters`) at the call site and pass the result.
- A string with two counts needs a plural substitution per count, not one variation for the sentence. The substitution's name is the argument label:

  ```json
  "stringUnit": { "state": "translated", "value": "%1$#@torrents@ selected · in %2$#@folders@" },
  "substitutions": {
    "torrents": { "argNum": 1, "formatSpecifier": "lld", "variations": { "plural": { … "%lld torrents" … } } },
    "folders":  { "argNum": 2, "formatSpecifier": "lld", "variations": { "plural": { … "%lld different folders" … } } }
  }
  ```

  gives `.Sheets.setLocationSubtitleMixed(torrents:folders:)`.
- Data stays data: torrent names, paths, hosts, URLs, version numbers and example values are arguments, never part of the key's text. A literal `%` in copy is `%%`.

## Naming

- Shape: `screen.element.role`, 2 to 4 lowerCamel segments. Xcode joins the segments into the symbol name (`addTorrent.files.summary` → `addTorrentFilesSummary`), so keep it readable.
- `screen` is the view or feature (`addTorrent`, `setLocation`, `serversPrefs`, `menu.torrent`), or, in `Support`, the type being described (`torrentStatus`, `rpcError`).
- `role` says what the string is: `title`, `sectionTitle`, `button`, `menuItem`, `toggle`, `label`, `placeholder`, `help` (tooltip), `accessibilityLabel`/`…Label`, `accessibilityValue`/`…Value`, `message`, `warning`, `caption`, `error`, `count`, `column`, `none` (the empty state of a cell).
- One key per meaning. The same English in two places with different jobs gets two keys ("Remove…" in a menu and "Remove" on a confirm button), so each can translate differently. Two places doing the same job share one key.
- No key whose whole symbol is a Swift keyword (`none`, `default`, `open`).
- The `comment` is for translators: where the string appears, what kind of control it is, and what each placeholder holds.

## Where it goes wrong

- **Parameters that carry copy take `LocalizedStringResource`.** A helper that takes `LocalizedStringKey` can't accept a symbol; one that takes `String` turns copy into data. `SheetButtonRow`, `FilePriorityPicker` and `ServerPathField` show the pattern.
- **AppKit and other `String` APIs** (`NSMenuItem`, `NSAlert`, `NSOpenPanel.message`, accessibility labels on AppKit cells, a `reason:` passed to Core): resolve first with `String(localized: .Area.key)`. These are invisible to the check, so look for them in review.
- **Never build a sentence from parts.** No `"\(a) · \(b)"` of two translated fragments, no English word chosen by a ternary inside a sentence. Write the whole sentence as one key, or one key per variant.
- **App Intents metadata** (`title`, `description`, `@Parameter`, `@Property`, `typeDisplayRepresentation`, `caseDisplayRepresentations`, `shortTitle`) is read at build time and must be a constant: `LocalizedStringResource("pauseTorrents.title", defaultValue: "Pause Torrents", table: "Intents")`. A generated symbol fails the build ("must have a compile-time constant value"). Add the key to `Intents.xcstrings` too. See `doc/app-intents.md`.
- **App Intents dialogs can't pick a plural form.** Resolve with `String(localized:)` and pass `IntentDialog(stringLiteral:)`.
- **App Shortcut phrases** (`TransmissionSwiftShortcuts`) live in a separate `AppShortcuts` table that Xcode creates when you add `AppShortcuts.xcstrings`. Add it when the first translation starts; until then the phrases are English-only.
- **Debug-only copy** (`#Preview`, Developer pane test data) uses `Text(verbatim:)`.

## Checking

`just check-strings` builds the app and runs `scripts/check_string_literals.py`; CI runs the script after the app build. It reports:

- literals the compiler extracted that aren't in a catalogue (from the build's `.stringsdata`);
- catalogue keys no code references.

It can't see English handed to a plain `String`. When touching UI code, grep the files for quoted English as well.

## Adding a language

1. Add the language in the project's Info → Localizations; every catalogue gains a column.
2. Translate in Xcode, or export and import XLIFF: `xcodebuild -exportLocalizations -project TransmissionSwift.xcodeproj -localizationPath <dir> -exportLanguage cs`, then `-importLocalizations`.
3. Fill in every plural category the language uses (CLDR): Czech needs `one`, `few` and `other`; `many` only applies to decimals.
4. Add `AppShortcuts.xcstrings` and translate the Siri phrases.
5. Check 0, 1, 2 and 5 for counts, and pseudo-localise for long strings (German) and right-to-left layout before shipping.
