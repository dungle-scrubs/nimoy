#!/bin/bash
# Synchronize the Xcode project's MARKETING_VERSION with .release-please-manifest.json.
#
# Run after a release-please cut so the app's CFBundleShortVersionString
# matches the git tag. Usage: scripts/sync-version.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MANIFEST="$ROOT/.release-please-manifest.json"
PBXPROJ="$ROOT/Nimoy.xcodeproj/project.pbxproj"

if [[ ! -f "$MANIFEST" ]]; then
    echo "error: $MANIFEST not found" >&2
    exit 1
fi

# Extract the version for the root package "." — pure JSON, no jq dependency.
VERSION=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["."])' "$MANIFEST")

if [[ -z "$VERSION" ]]; then
    echo "error: could not read version from manifest" >&2
    exit 1
fi

echo "Syncing MARKETING_VERSION -> $VERSION"

# Replace all MARKETING_VERSION = X.Y.Z; lines (app + tests, Debug + Release).
sed -i '' -e "s/MARKETING_VERSION = [^;]*;/MARKETING_VERSION = $VERSION;/g" "$PBXPROJ"

echo "Done. Verify with: grep MARKETING_VERSION $PBXPROJ"
