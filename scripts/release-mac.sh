#!/bin/sh
# Makes the signed disk image on this Mac, with the same script as the Release workflow.
# Usage: BOOTLEG_SIGNING_IDENTITY="Developer ID Application: ..." sh scripts/release-mac.sh DIRECTORY
# `xcrun notarytool store-credentials bootleg` makes the login for Apple.
set -eu
: "${BOOTLEG_SIGNING_IDENTITY:?Set BOOTLEG_SIGNING_IDENTITY to the name of a Developer ID certificate}"
out=$(mkdir -p "$1" && cd "$1" && pwd)
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export BOOTLEG_VERSION="${BOOTLEG_VERSION:-$(cat VERSION)}"
export BOOTLEG_NOTARY_PROFILE="${BOOTLEG_NOTARY_PROFILE:-bootleg}"
sh scripts/bundle-mac.sh "$work"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$work/Bootleg.app" "$work/Bootleg.app.zip"
bash .github/release/sign-macos.sh "$work/Bootleg.app.zip" "$out"
