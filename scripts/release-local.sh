#!/bin/bash
# Local release pipeline for Nimoy.
#
# Replaces the removed GitHub-Actions build/sign/notarize job. Run on your Mac
# after release-please has cut a tag (i.e. its PR merged). This script:
#
#   1. resolves the version from .release-please-manifest.json
#   2. archives Nimoy in Release config with your Developer ID
#   3. exports a signed .app
#   4. submits to notarytool, waits, staples
#   5. zips + sha256
#   6. attaches the assets to the GitHub release for the tag
#   7. (optional) bumps the Homebrew cask
#
# Prereqs (one-time):
#   - gh auth login   (for uploading release assets)
#   - Your Developer ID Application cert + private key in a keychain
#   - An app-specific password for notarytool, stored via:
#         xcrun notarytool store-credentials "NIMOY_NOTARY" \
#             --apple-id <your-apple-id> --team-id <team-id> --password <app-password>
#
# Usage:
#   scripts/release-local.sh                 # version from manifest
#   scripts/release-local.sh 0.1.4           # explicit version
#   scripts/release-local.sh 0.1.4 --no-upload   # build only, don't publish
#   scripts/release-local.sh 0.1.4 --cask dungle-scrubs/homebrew-nimoy
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# ── Args ──────────────────────────────────────────────────────────────────
VERSION="${1:-}"
UPLOAD=1
CASK_TAP=""
if [[ $# -ge 2 ]]; then shift; fi
while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-upload) UPLOAD=0 ;;
        --cask) shift; CASK_TAP="${1:?--cask requires a value}" ;;
        *) echo "unknown arg: $1" >&2; exit 2 ;;
    esac
    shift
done

# ── Version ───────────────────────────────────────────────────────────────
if [[ -z "$VERSION" ]]; then
    VERSION=$(python3 -c 'import json; print(json.load(open(".release-please-manifest.json"))["."])')
fi
TAG="v${VERSION}"
echo "▶ Releasing Nimoy ${TAG}"

# ── Sanity ────────────────────────────────────────────────────────────────
command -v xcodebuild >/dev/null || { echo "xcodebuild not found" >&2; exit 1; }
command -v gh >/dev/null        || { echo "gh not found (needed for upload)" >&2; [[ $UPLOAD -eq 1 ]] && exit 1 || true
}

# Keychain profile created ahead of time via `xcrun notarytool store-credentials`.
NOTARY_PROFILE="${NIMOY_NOTARY_PROFILE:-NIMOY_NOTARY}"
# Developer ID team id (10 chars). Override with NIMOY_TEAM_ID if needed.
TEAM_ID="${NIMOY_TEAM_ID:-}"
SIGN_IDENTITY="${NIMOY_SIGN_IDENTITY:-Developer ID Application}"

BUILD_DIR="$ROOT/build/release-$VERSION"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

# ── 1. Archive ────────────────────────────────────────────────────────────
echo "▶ Archiving (Release)…"
ARCHIVE_XCARGS=(
    CODE_SIGN_IDENTITY="$SIGN_IDENTITY"
    CODE_SIGNING_REQUIRED=YES
    CODE_SIGNING_ALLOWED=YES
)
if [[ -n "$TEAM_ID" ]]; then
    ARCHIVE_XCARGS+=("DEVELOPMENT_TEAM=$TEAM_ID")
fi
xcodebuild archive \
    -project "$ROOT/Nimoy.xcodeproj" \
    -scheme Nimoy \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -archivePath "$BUILD_DIR/Nimoy.xcarchive" \
    "${ARCHIVE_XCARGS[@]}"

# ── 2. Export signed .app ─────────────────────────────────────────────────
echo "▶ Exporting signed .app…"
cat > "$BUILD_DIR/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>signingStyle</key>
    <string>automatic</string>
</dict>
</plist>
EOF
xcodebuild -exportArchive \
    -archivePath "$BUILD_DIR/Nimoy.xcarchive" \
    -exportPath "$BUILD_DIR/export" \
    -exportOptionsPlist "$BUILD_DIR/ExportOptions.plist"

APP="$BUILD_DIR/export/Nimoy.app"
[[ -d "$APP" ]] || { echo "export did not produce Nimoy.app" >&2; exit 1; }

# ── 3. Notarize + staple ──────────────────────────────────────────────────
echo "▶ Notarizing via profile '$NOTARY_PROFILE'…"
ZIP_FOR_NOTARY="$BUILD_DIR/Nimoy-for-notary.zip"
ditto -c -k --keepParent "$APP" "$ZIP_FOR_NOTARY"
xcrun notarytool submit "$ZIP_FOR_NOTARY" --keychain-profile "$NOTARY_PROFILE" --wait
echo "▶ Stapling…"
xcrun stapler staple "$APP"
spctl -a -vvv -t exec "$APP"

# ── 4. Distributable zip + sha256 ─────────────────────────────────────────
DIST_ZIP="$BUILD_DIR/Nimoy-${VERSION}.zip"
ditto -c -k --keepParent "$APP" "$DIST_ZIP"
SHA=$(shasum -a 256 "$DIST_ZIP" | awk '{print $1}')
echo "$SHA  $(basename "$DIST_ZIP")" > "$DIST_ZIP.sha256"
echo "▶ Built: $DIST_ZIP"
echo "  sha256: $SHA"

# ── 5. (optional) Upload to the GitHub release for $TAG ───────────────────
if [[ $UPLOAD -eq 1 ]]; then
    echo "▶ Uploading assets to release ${TAG}…"
    gh release upload "$TAG" "$DIST_ZIP" "$DIST_ZIP.sha256" --clobber
else
    echo "▶ --no-upload: skipping upload. Assets are in $BUILD_DIR"
fi

# ── 6. (optional) Bump Homebrew cask ──────────────────────────────────────
if [[ -n "$CASK_TAP" ]]; then
    echo "▶ Bumping cask $CASK_TAP…"
    "$ROOT/scripts/bump-cask.sh" "$CASK_TAP" "$VERSION" "$SHA"
fi

echo "✓ Done."
