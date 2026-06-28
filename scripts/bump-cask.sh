#!/bin/bash
# Update the Nimoy Homebrew cask to a new version + sha256, then open a PR.
#
# Usage: scripts/bump-cask.sh <cask-tap> <version> <sha256>
#   cask-tap   e.g. "dungle-scrubs/homebrew-nimoy"
#   version    e.g. "0.1.4"
#   sha256     sha256 of Nimoy-<version>.zip
#
# Requires GH_TOKEN with write access to the cask tap repo.
set -euo pipefail

CASK_TAP="${1:?usage: bump-cask.sh <cask-tap> <version> <sha256>}"
VERSION="${2:?missing version}"
SHA256="${3:?missing sha256}"

# Cask file name is expected to match the project name.
CASK_NAME="nimoy"
CASK_FILE="Casks/${CASK_NAME}.rb"
REPO_DIR="$(mktemp -d)"
BRANCH="bump-${CASK_NAME}-${VERSION}"

echo "Cloning ${CASK_TAP} into ${REPO_DIR}"
gh repo clone "$CASK_TAP" "$REPO_DIR" -- --depth 1
cd "$REPO_DIR"
git checkout -b "$BRANCH"

if [[ ! -f "$CASK_FILE" ]]; then
    echo "error: $CASK_FILE not found in $CASK_TAP" >&2
    exit 1
fi

echo "Bumping $CASK_FILE -> version $VERSION, sha256 $SHA256"

# Replace version and sha256 lines. Handles both single and double quotes.
sed -i '' -E \
    -e "s/version *\"[^\"]*\"/version \"${VERSION}\"/" \
    -e "s/sha256 *\"[^\"]*\"/sha256 \"${SHA256}\"/" \
    "$CASK_FILE"

git add "$CASK_FILE"
git commit -m "bump ${CASK_NAME} ${VERSION}"

echo "Pushing branch ${BRANCH} and opening PR"
git push -u origin "$BRANCH"

gh pr create \
    --title "bump ${CASK_NAME} ${VERSION}" \
    --body "Automated version bump for Nimoy ${VERSION} (sha256 \`${SHA256}\`)." \
    --base main \
    --head "$BRANCH"
