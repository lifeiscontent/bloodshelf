#!/bin/sh
# Makes the disk image "Bootleg.dmg", which a person can install on a different Mac.
# Usage: SIGN_AS="Developer ID Application: ..." sh release.sh [DIRECTORY]
# Apple must approve the image. The login for Apple is the keychain profile in NOTARY_PROFILE, which
# `xcrun notarytool store-credentials` makes. The default profile is "bootleg".
set -eu
: "${SIGN_AS:?Set SIGN_AS to the name of a Developer ID certificate}"
to=$(cd "${1:-$(dirname "$0")}" && pwd)
cd "$(dirname "$0")"
image="$to/Bootleg.dmg"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/disk"
sh bundle.sh "$work/disk"
codesign --verify --strict --deep "$work/disk/Bootleg.app"
ln -s /Applications "$work/disk/Applications"
rm -f "$image"
hdiutil create -quiet -volname Bootleg -srcfolder "$work/disk" -fs HFS+ -format UDZO "$image"
codesign --sign "$SIGN_AS" --timestamp "$image"
# The program ends with 0 also when Apple refuses the image. `stapler` fails in that case.
xcrun notarytool submit "$image" --keychain-profile "${NOTARY_PROFILE:-bootleg}" --wait
xcrun stapler staple "$image"
echo "ok: $image"
