# TransmissionSwift — Agent Instructions

Native SwiftUI macOS remote control for the Transmission BitTorrent daemon (native equivalent of [transgui](https://github.com/transmission-remote-gui/transgui)). macOS-only, min macOS 26.1, universal binary.

**Read `ARCHITECTURE.md` first** — durable architectural decisions. If anything here contradicts it, `ARCHITECTURE.md` wins; propose updating this file.

## Build, test, run

Use `just <recipe>`; `just --list` shows all. The justfile wraps the common commands, including the Xcode `DEVELOPER_DIR` that package tests need (the CLT `swift` lacks the `Testing` module). Key recipes: `build`, `test` (packages + app), `test-packages` (fast: RPC + Core), `test-snapshot` (daemon-free UI test), `daemon`, `format`, `lint`, `check-strings` (copy vs String Catalogs).

Inside Xcode, prefer the `xcode` MCP tools (`BuildProject`, `RunSomeTests`, `XcodeRefreshCodeIssuesInFile`) over raw `xcodebuild` — they pre-parse output and save context.

## Toolchain

- The App Intents UI tests are a separate, compile-gated lane: `just test-appintents` passes `-DAPP_INTENTS_UI_TESTS` and preflights `AppIntentsTesting` with `scripts/check_appintents_toolchain.swift`.
- Never add that define to the default test build. The main UI suite must not link `AppIntentsTesting`; a mismatched Xcode/macOS pair would otherwise stop every UI test from loading.
- Pin the Xcode/macOS pair in CI. Xcode 27.2's `AppIntentsTesting` did not load against macOS 27.0.1 (missing `AppIntentsTypeSupport` symbol). Update both together, or use the pair baked into the runner image.

## Conventions

- **Style:** swift-format owns it (`.swift-format`, 4 spaces). Run it; don't argue.
- Strong types, no force-unwrapping, typed errors over `Error` strings.
- Comments only when *why* is non-obvious; no "what" comments.
- Tests: Swift Testing (`@Test`, `#expect`); XCUIAutomation for UI.
- Packages use `.swiftLanguageMode(.v6)` (strict concurrency). `-warnings-as-errors` runs in CI (`swift test -Xswiftc -warnings-as-errors`), not in `Package.swift` — it conflicts with Xcode's `-suppress-warnings` for package deps. Don't add it to manifests.

## Localisation

British English (en-GB) is the development language. Copy lives in one String Catalog per app area (`TransmissionSwift/<Area>.xcstrings`: `App`, `Components`, `Inspector`, `Intents`, `Preferences`, `Sheets`, `Support`, `TorrentList`) under semantic, manually managed keys. Code reads them through Xcode's generated symbols, never through English literals. Full workflow, naming and pitfalls: `doc/localisation.md`. After changing copy, run `just check-strings`.

- **Add copy in the catalogue first**, then use the symbol: key `addTorrent.files.selectedCount`, value `%1$(count)lld files selected`, used as `Text(.Sheets.addTorrentFilesSelectedCount(count: n))`. Edit the JSON or use Xcode's String Catalog editor; set `"extractionState": "manual"` and write the translator `comment` there, not in code.
- **Key shape:** `screen.element.role`, 2 to 4 lowerCamel segments (`setLocation.applyButton`, `inspector.files.priorityMenu`). One key per meaning: the same English in two places with different jobs gets two keys.
- **Name every placeholder** (`%1$(name)@`, `%2$(count)lld`); the names become the argument labels. In a plural substitution the substitution's name is the label.
- **Parameters that carry copy take `LocalizedStringResource`**, not `LocalizedStringKey` or `String`, so a symbol can be passed in. AppKit and other `String` APIs get `String(localized: .Area.key)`; the check can't see English passed to them.
- **App Intents metadata** (`title`, `description`, `@Parameter`, `typeDisplayRepresentation`, `caseDisplayRepresentations`, `shortTitle`) must be a constant literal, so it can't use a symbol: write `LocalizedStringResource("pauseTorrents.title", defaultValue: "Pause Torrents", table: "Intents")`. `Localizable.xcstrings` only holds the `parameterSummary` App Intents extracts on its own.

- **UK spelling.** Copy, comments and docs use British English: `colour`, `honour`, `normalise`, `anonymise`, `catalogue`, `licence` (noun). Keep API identifiers and Apple product names as they are: `Color`, `LocalizedStringResource`, `String Catalog`.
- **One string per message.** Never assemble a sentence from translatable fragments or English suffixes (`"\(n) torrent" + (n == 1 ? "" : "s")`). Write the plural form as a variation of one key and pass the count; AppKit's `^[…](inflect: true)` markup is English-only and must not come back.
- **One substitution per count.** A string with several counts needs a plural substitution for each of them, keyed to its argument number, not one variation for the whole sentence — otherwise only the first number agrees.
- **App Intents have no plural selection.** `LocalizedStringResource` cannot pick a plural variant, so resolve the sentence with `String(localized:)` first and hand the finished `String` to the intent.
- **Glyphs stay out of copy.** Emojis, arrows and warning glyphs are code, not text: use `Label(_, systemImage:)` or an SF Symbol image, never inside a translatable string. Only words get translated.
- **Packages hold no copy.** `TransmissionRPC` and `TransmissionCore` throw typed errors and expose typed states (`TorrentError`, `TrackerAnnounceStatus`), never sentences. The app target writes the text: error messages in `Support/ErrorDisplay.swift` through retroactive `LocalizedError` conformances, everything else in `Support/DomainDisplay.swift`. Strings a package carries are daemon data or diagnostics.
- **Every user-visible string is localisable.** Pass a generated symbol to `Text`, `Button`, `Label`, `.help`, `.alert`, or `String(localized:)`. A plain `String` returned from a model or service is not localised; give it a key where it becomes copy.
- **Don't bake English word order into code.** Keep placeholders inside the sentence; don't concatenate fragments to reorder grammar.
- **Format with the platform.** Use `FormatStyle`, `DateFormatter`, `ByteCountFormatter`/`Measurement`, and `ListFormatter` instead of hand-built units or separators.
- **Don't translate data.** Hostnames, URLs, paths, torrent names and version numbers go through `Text(verbatim:)`.

A count string needs a plural variation in the catalogue for every language, with the CLDR categories that language uses — Czech needs `one`, `few` and `other`, and `many` only reaches decimals. Check 0/1/2/5 and pseudo-localise long strings (German) and RTL (Arabic/Hebrew) before shipping a translation.

## Architecture

Layering is compiler-enforced: app target → `TransmissionCore` → `TransmissionRPC` → Foundation. A dependency crossing it the wrong way means a refactor, not a workaround. Keep `TransmissionRPC`/`TransmissionCore` free of `AppKit` and SwiftUI (keeps an iOS target possible). Details in `ARCHITECTURE.md`.

## Development notes

- `reference/` (gitignored) caches both RPC specs: legacy 4.0.6 (**the protocol we implement**) and JSON-RPC 2.0 (4.1+). See `reference/README.md` to re-fetch.
- RPC fixtures in `Packages/TransmissionRPC/Tests/TransmissionRPCTests/Fixtures/` were captured from a real daemon with `curl`; recapture rather than hand-edit.
- Opt-in E2E UI test (needs the dev daemon): `TEST_RUNNER_TRANSMISSION_E2E=1 xcodebuild test -project TransmissionSwift.xcodeproj -scheme TransmissionSwift -only-testing:TransmissionSwiftUITests`.
- New files in a Swift package: create under `Sources/<package>/`; SPM picks them up.
- New files in the app target: filesystem-synchronised groups pick them up from disk, so no pbxproj edit for sources. Structural pbxproj edits are fine — keep them small and build immediately.

## Snapshot capture & replay

Reproduce a real-daemon bug with no daemon: Settings → Developer → **Capture Snapshot…** (redacts, then leak-checks), then replay read-only off the committed fixture:

```bash
open Build/Products/Debug/TransmissionSwift.app --args --snapshot TransmissionSwiftUITests/Fixtures/snapshot-10-torrents.json
```

Debug builds carry a read-only `/` sandbox exception, so this works from the repo; Release is sandboxed to `~/Downloads`. `--snapshot` forces ephemeral profiles (never written to `servers.json`). Design and remaining gotchas: `doc/snapshot-replay.md`.

## Working efficiently

Sessions default to a mid-tier model on purpose:

- Delegate broad exploration ("where is X handled?") to a cheap subagent (Claude Code: `Explore`/`Agent` on `haiku`) instead of reading many files in the main loop.
- Orient from `doc/appkit-decomposition.md` before reading source; don't re-read files already in context; don't dump raw `xcodebuild` output.
- If a task stalls (architecture change, concurrency debugging, RPC design), say so and suggest a stronger model (`/model opus`) instead of grinding.
- Jonas is a web-backend dev new to SwiftUI: frame native concepts with backend analogues when useful. Prefer a cross-stack slice for validating larger plans; save plans that won't fit one session under `doc/`.

## Tooling & Git

- `prek` (pre-commit drop-in): `brew install prek && prek install`. Hooks auto-format `.swift` and run hygiene checks; CI mirrors them plus build/test (`.github/workflows/ci.yml`).
- Don't commit or create branches unless asked.

## Don't

- Don't reintroduce SwiftData without a documented reason in `ARCHITECTURE.md`.
- Don't add Combine.
- Don't add third-party Swift packages without checking maintenance (stars, last commit, contributors) — we rejected `mogeko/transmission-rpc`.
- Don't add files to the app target without confirming with a human.
