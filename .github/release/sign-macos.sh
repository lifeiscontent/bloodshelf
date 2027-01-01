#!/usr/bin/env bash
# sign-macos.sh <unsigned Bloodshelf.app zip> <out dir>: signs Bloodshelf.app and the server inside it with
# the Developer ID identity, notarizes and staples the app, and writes from it:
#   Bloodshelf-<version>-macos-arm64.zip  (for updates)
#   Bloodshelf-<version>-macos-arm64.dmg  (signed, notarized and stapled, with a link to /Applications)
# each with its .sha256. The app is data here: it is never started.
#
# Environment: BLOODSHELF_VERSION and BLOODSHELF_SIGNING_IDENTITY. The login for Apple is the keychain
# profile BLOODSHELF_NOTARY_PROFILE, or BLOODSHELF_NOTARY_KEY, BLOODSHELF_NOTARY_KEY_ID and
# BLOODSHELF_NOTARY_ISSUER (macos-credentials.sh). BLOODSHELF_KEYCHAIN is the keychain of the identity, if
# it is not the keychain of the user.
. "$(dirname "$0")/lib.sh"

input=$1
out=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out"
zip_name="Bloodshelf-$BLOODSHELF_VERSION-macos-arm64.zip"
dmg_name="Bloodshelf-$BLOODSHELF_VERSION-macos-arm64.dmg"

/usr/bin/ditto -x -k "$input" "$work/unpacked"
app="$work/unpacked/Bloodshelf.app"
if [ ! -d "$app" ] || [ "$(find "$work/unpacked" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" != 1 ]; then
  die "The macOS build must hold exactly Bloodshelf.app."
fi
plist="$app/Contents/Info.plist"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" = com.seriouslyseriousllc.bloodshelf.mac ] ||
  die "Bloodshelf.app has the wrong bundle identifier."
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" = "$BLOODSHELF_VERSION" ] ||
  die "Bloodshelf.app is not version $BLOODSHELF_VERSION."

# Other code in the bundle would ship unsigned or unnoticed.
found=$(cd "$app" && find . -type f -exec sh -c 'file -b "$1" | grep -q Mach-O && printf "%s\n" "${1#./}"' _ {} \; | LC_ALL=C sort | tr '\n' ' ')
[ "$found" = "Contents/Helpers/bloodshelf-server Contents/MacOS/bloodshelf " ] || die "Unexpected code in Bloodshelf.app: $found"

if [ -n "${BLOODSHELF_NOTARY_PROFILE:-}" ]; then
  login=(--keychain-profile "$BLOODSHELF_NOTARY_PROFILE")
else
  login=(--key "$BLOODSHELF_NOTARY_KEY" --key-id "$BLOODSHELF_NOTARY_KEY_ID" --issuer "$BLOODSHELF_NOTARY_ISSUER")
fi
keychain=()
[ -z "${BLOODSHELF_KEYCHAIN:-}" ] || keychain=(--keychain "$BLOODSHELF_KEYCHAIN")

sign() { codesign --force --timestamp ${keychain[@]+"${keychain[@]}"} --sign "$BLOODSHELF_SIGNING_IDENTITY" "$@"; }

notarize() { # <path> <label>
  local json="$work/notary-$2.json" status id
  xcrun notarytool submit "$1" "${login[@]}" --wait --timeout 45m --output-format json > "$json" || true
  cat "$json"
  echo
  status=$(jq -r '.status // empty' "$json" 2>/dev/null || true)
  if [ "$status" != Accepted ]; then
    id=$(jq -r '.id // empty' "$json" 2>/dev/null || true)
    [ -z "$id" ] || xcrun notarytool log "$id" "${login[@]}" || true
    die "Notarization of the $2 ended with status '${status:-unknown}'."
  fi
}

# The signature of the app contains the signature of the server, thus the server comes first.
sign --options runtime "$app/Contents/Helpers/bloodshelf-server"
sign --options runtime "$app"
codesign --verify --deep --strict --verbose=2 "$app"

# The app first, thus its ticket is inside both files.
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$work/notarize.zip"
notarize "$work/notarize.zip" app
xcrun stapler staple "$app"

rm -f "$out/$zip_name" "$out/$zip_name.sha256" "$out/$dmg_name" "$out/$dmg_name.sha256"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$out/$zip_name"
(cd "$out" && shasum -a 256 "$zip_name" > "$zip_name.sha256")

mkdir "$work/staging"
/usr/bin/ditto "$app" "$work/staging/Bloodshelf.app"
ln -s /Applications "$work/staging/Applications"
# hdiutil on hosted runners sometimes fails because the resource is busy.
for attempt in 1 2 3 4 5; do
  hdiutil create -quiet -fs APFS -format ULFO -volname Bloodshelf -srcfolder "$work/staging" "$out/$dmg_name" && break
  [ "$attempt" -lt 5 ] || die "hdiutil create failed after 5 attempts."
  rm -f "$out/$dmg_name"
  sleep 10
done
sign "$out/$dmg_name"
notarize "$out/$dmg_name" "disk image"
xcrun stapler staple "$out/$dmg_name"
(cd "$out" && shasum -a 256 "$dmg_name" > "$dmg_name.sha256")
ls -l "$out"
