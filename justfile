# TransmissionSwift — common tasks.
# Run `just --list` to see recipes. Assumes Xcode + `xcbeautify` installed.
# Package tests must run under the full Xcode toolchain (the CLT `swift`
# lacks the `Testing` module), so every `swift test` is prefixed with
# DEVELOPER_DIR — see AGENTS.md.

set shell := ["sh", "-cu"]

project := "TransmissionSwift.xcodeproj"
scheme := "TransmissionSwift"
xcode_toolchain := "/Applications/Xcode.app/Contents/Developer"
snapshot_fixture := "TransmissionSwiftUITests/Fixtures/snapshot-10-torrents.json"

# List available recipes.
default:
    @just --list

# Format all Swift sources in place.
format:
    swift format --in-place --recursive .

# Check formatting without writing (CI-style).
lint:
    swift format lint --strict --recursive .

# Fast package tests (TransmissionRPC + TorrentMetainfo + TransmissionCore).
test-packages: test-rpc test-metainfo test-core

# Test TransmissionRPC package.
test-rpc:
    cd Packages/TransmissionRPC && DEVELOPER_DIR="{{ xcode_toolchain }}" swift test

# Test TorrentMetainfo package.
test-metainfo:
    cd Packages/TorrentMetainfo && DEVELOPER_DIR="{{ xcode_toolchain }}" swift test

# Test TransmissionCore package.
test-core:
    cd Packages/TransmissionCore && DEVELOPER_DIR="{{ xcode_toolchain }}" swift test

# Package tests with -warnings-as-errors (matches CI).
test-packages-strict:
    cd Packages/TransmissionRPC && DEVELOPER_DIR="{{ xcode_toolchain }}" swift test --enable-code-coverage -Xswiftc -warnings-as-errors
    cd Packages/TorrentMetainfo && DEVELOPER_DIR="{{ xcode_toolchain }}" swift test --enable-code-coverage -Xswiftc -warnings-as-errors
    cd Packages/TransmissionCore && DEVELOPER_DIR="{{ xcode_toolchain }}" swift test --enable-code-coverage -Xswiftc -warnings-as-errors

# Build the macOS app (Debug).
build:
    set -o pipefail; xcodebuild -project {{ project }} -scheme {{ scheme }} -configuration Debug -destination 'platform=macOS' build | (command -v xcbeautify >/dev/null && xcbeautify || cat)

# Fail if app code passes an English literal where catalogue copy belongs.
check-strings: build
    python3 scripts/check_string_literals.py "$(ls -td ~/Library/Developer/Xcode/DerivedData/TransmissionSwift-* | head -1)"

# Run the full app test suite (unit + UI, sandboxed test container).
test-app: _kill-stale
    set -o pipefail; xcodebuild -project {{ project }} -scheme {{ scheme }} -destination 'platform=macOS' test | (command -v xcbeautify >/dev/null && xcbeautify || cat)

# Alias for the full local test pass: packages + app.
test: test-packages test-app

# Run only the daemon-free snapshot UI tests (no credentials, no daemon; the E2E test skips itself).
test-snapshot: _kill-stale
    set -o pipefail; xcodebuild -project {{ project }} -scheme {{ scheme }} -destination 'platform=macOS' test -only-testing:TransmissionSwiftUITests/TransmissionSwiftUITests | (command -v xcbeautify >/dev/null && xcbeautify || cat)

# Start the local dev daemon (needs `brew install transmission-cli`).
daemon:
    transmission-daemon -g ~/.transmission-dev -t -u dev -v devpass -p 9091 -w /tmp/transmission-dev-downloads

# Run the opt-in E2E UI test against a local daemon (start `just daemon` first).
test-e2e: _kill-stale
    set -o pipefail; TEST_RUNNER_TRANSMISSION_E2E=1 xcodebuild -project {{ project }} -scheme {{ scheme }} -destination 'platform=macOS' test -only-testing:TransmissionSwiftUITests | (command -v xcbeautify >/dev/null && xcbeautify || cat)

# Run the AppIntentsTesting integration tests locally. Needs Xcode 27+ and a code
# signing team shared by the app and the test runner; `-allowProvisioningUpdates`
# creates a development certificate on first run if you're signed into Xcode.
# Defaults to the project's team — override with `just test-appintents <TEAM_ID>`.
test-appintents team="JK45236K44": _kill-stale
    xcrun swift scripts/check_appintents_toolchain.swift
    set -o pipefail; TEST_RUNNER_TRANSMISSION_APPINTENTS=1 xcodebuild -project {{ project }} -scheme {{ scheme }} -destination 'platform=macOS' -allowProvisioningUpdates DEVELOPMENT_TEAM={{ team }} 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) APP_INTENTS_UI_TESTS' test -only-testing:TransmissionSwiftUITests/AppIntentsUITests | (command -v xcbeautify >/dev/null && xcbeautify || cat)

# Launch a Debug build showing the committed snapshot fixture (read-only, no daemon).
run-snapshot snapshot="{{ snapshot_fixture }}":
    open Build/Products/Debug/TransmissionSwift.app --args --snapshot {{ snapshot }}

# Like run-snapshot, but the replay ticks like a live daemon every `poll` seconds, each response delayed by `latency` seconds.
run-snapshot-live poll="1" latency="0.3" snapshot="{{ snapshot_fixture }}":
    open Build/Products/Debug/TransmissionSwift.app --args --snapshot {{ snapshot }} --snapshot-poll {{ poll }} --snapshot-latency {{ latency }}

# Preview the Pages site locally: render into build/site, then serve it.
serve:
    uv run --no-project scripts/build_site.py
    python3 -m http.server 4000 --directory build/site

# Release the version at the top of CHANGELOG.md: gate on a clean, green main, then dispatch the release pipeline.
release:
    #!/usr/bin/env bash
    set -euo pipefail
    fail() { echo "error: $*" >&2; exit 1; }

    [ -z "$(git status --porcelain)" ] || fail "commit or stash your changes first"
    [ "$(git branch --show-current)" = main ] || fail "release from main"
    git fetch --quiet origin main
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "main is not in sync with origin/main"

    version=$(grep -m1 -E '^## ' CHANGELOG.md | cut -d' ' -f2)
    echo "$version" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' \
        || fail "the first '## ' heading in CHANGELOG.md must be '## X.Y.Z', not '## $version'"
    if git rev-parse -q --verify "refs/tags/v$version" >/dev/null; then
        fail "v$version is already tagged — bump the CHANGELOG heading, or re-run the failed release from the Actions tab"
    fi

    # The pipeline publishes whatever commit main points at, so it must be the
    # commit CI passed on.
    notes=$(awk -v v="$version" '/^## / { p = ($2 == v); next } p' CHANGELOG.md)
    grep -q '^- ' <<< "$notes" || fail "the $version section in CHANGELOG.md has no entries"

    sha=$(git rev-parse HEAD)
    conclusion=$(gh run list --workflow ci.yml --commit "$sha" --limit 1 --json conclusion -q '.[0].conclusion')
    [ "$conclusion" = success ] \
        || fail "CI for $(git rev-parse --short "$sha") is not green ($conclusion) — wait for it, then run this again"

    echo "Release notes for $version:"
    echo "$notes"
    echo
    read -rp "Dispatch the release for $version? [y/N] " answer
    [ "$answer" = y ] || fail "cancelled"

    gh workflow run release.yml -f version="$version"
    echo "Dispatched. If it stops part-way, use 'Re-run failed jobs' on that run:"
    echo "a fresh dispatch fails once the GitHub release exists."

# Fast verification: formatting + package tests.
check: lint test-packages

# Mirror CI locally: hooks + strict package tests + build + app tests.
ci: test-packages-strict build test-app
    prek run --all-files

# A leftover app or test runner from an earlier run makes UI tests attach to the wrong process.
_kill-stale:
    pkill -9 -x TransmissionSwift && sleep 1 || true
    pkill -9 -f TransmissionSwiftUITests-Runner || true
