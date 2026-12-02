#!/usr/bin/env bash

# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Renders packaging/transmission-swift.rb from a published stable release and
# pushes it to the Homebrew tap. Version and sha256 come from the GitHub
# release itself, so re-running is safe: an unchanged cask is a no-op.
#
# Usage: scripts/update_cask.sh [vX.Y.Z]   (default: latest stable release)
# Needs an authenticated `gh` and push access to the tap over SSH.

set -euo pipefail

REPO="${GITHUB_REPOSITORY:-jvacek/TransmissionSwift}"
TAP_URL="${TAP_URL:-git@github.com:jvacek/homebrew-tap.git}"
TEMPLATE="$(cd "$(dirname "$0")/.." && pwd)/packaging/transmission-swift.rb"

if [ $# -gt 0 ]; then
    endpoint="releases/tags/$1"
else
    endpoint="releases/latest"
fi

# The cask URL hardcodes this asset name, so match it exactly.
IFS=$'\t' read -r tag prerelease digest < <(gh api "repos/$REPO/$endpoint" --jq '
    .tag_name as $t
    | [$t, .prerelease, ([.assets[] | select(.name == "TransmissionSwift-\($t)-universal.zip") | .digest][0] // "")]
    | @tsv')

if [ "$prerelease" != "false" ]; then
    echo "$tag is a pre-release; the cask only tracks stable releases." >&2
    exit 1
fi
if ! [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Unexpected tag '$tag'; expected vX.Y.Z." >&2
    exit 1
fi
if ! [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "$tag has no universal zip with a sha256 digest (got '$digest')." >&2
    exit 1
fi

version="${tag#v}"
sha="${digest#sha256:}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

git clone --quiet --depth 1 "$TAP_URL" "$work"
mkdir -p "$work/Casks"
sed -e "s/@VERSION@/$version/" -e "s/@SHA256@/$sha/" -e '/^# The release workflow/d' \
    "$TEMPLATE" > "$work/Casks/transmission-swift.rb"

if [ -z "$(git -C "$work" status --porcelain)" ]; then
    echo "Tap already has transmission-swift $version; nothing to do."
    exit 0
fi

git -C "$work" add Casks/transmission-swift.rb
git -C "$work" commit --quiet -m "transmission-swift $version"
git -C "$work" push --quiet
echo "Pushed transmission-swift $version ($sha) to the tap."
