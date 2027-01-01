#!/bin/sh
# Makes the signed disk image on this Mac, with the same script as the Release workflow.
# Usage: BLOODSHELF_SIGNING_IDENTITY="Developer ID Application: ..." sh scripts/release-mac.sh DIRECTORY
# `xcrun notarytool store-credentials bloodshelf` makes the login for Apple.
set -eu
: "${BLOODSHELF_SIGNING_IDENTITY:?Set BLOODSHELF_SIGNING_IDENTITY to the name of a Developer ID certificate}"
out=$(mkdir -p "$1" && cd "$1" && pwd)
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export BLOODSHELF_VERSION="${BLOODSHELF_VERSION:-$(cat VERSION)}"
export BLOODSHELF_NOTARY_PROFILE="${BLOODSHELF_NOTARY_PROFILE:-bloodshelf}"
sh scripts/bundle-mac.sh "$work"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$work/Bloodshelf.app" "$work/Bloodshelf.app.zip"
bash .github/release/sign-macos.sh "$work/Bloodshelf.app.zip" "$out"
