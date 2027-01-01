#!/usr/bin/env bash
# sign-ios.sh <Bootleg.app> <profile> <out dir>: signs the app for iPhone and iPad with the Apple
# Distribution identity and the App Store profile, and writes Bootleg-<version>.ipa. The app is data
# here: it is never started.
#
# Environment: BOOTLEG_IOS_IDENTITY, the name of the identity. BOOTLEG_KEYCHAIN is the keychain of the
# identity, if it is not the keychain of the user.
. "$(dirname "$0")/lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/Payload" "$3"
app="$work/Payload/Bootleg.app"
/usr/bin/ditto "$1" "$app"
plist="$app/Info.plist"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" = app.bootleg.phone ] ||
  die "Bootleg.app has the wrong bundle identifier."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")

# Other code in the bundle would ship unsigned or unnoticed.
found=$(cd "$app" && find . -type f -exec sh -c 'file -b "$1" | grep -q Mach-O && printf "%s\n" "${1#./}"' _ {} \; | LC_ALL=C sort | tr '\n' ' ')
[ "$found" = "bootleg " ] || die "Unexpected code in Bootleg.app: $found"

cp "$2" "$app/embedded.mobileprovision"
security cms -D -i "$2" -o "$work/profile.plist"
plutil -extract Entitlements xml1 -o "$work/rights.plist" "$work/profile.plist"
# The app uses no shared keychain.
plutil -remove keychain-access-groups "$work/rights.plist"
keychain=()
[ -z "${BOOTLEG_KEYCHAIN:-}" ] || keychain=(--keychain "$BOOTLEG_KEYCHAIN")
codesign --force --timestamp ${keychain[@]+"${keychain[@]}"} --entitlements "$work/rights.plist" --generate-entitlement-der --sign "$BOOTLEG_IOS_IDENTITY" "$app"
codesign --verify --strict --verbose=2 "$app"
ipa="$3/Bootleg-$version.ipa"
rm -f "$ipa"
(cd "$work" && /usr/bin/zip -qry out.ipa Payload) && mv "$work/out.ipa" "$ipa"
echo "ok: $ipa"
