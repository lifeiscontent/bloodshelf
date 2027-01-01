#!/usr/bin/env bash
# Checks the signed files as another Mac does, and starts the app. Usage: scripts/verify-mac.sh DIRECTORY
set -euo pipefail
dir=$1
version=${BLOODSHELF_VERSION:-$(cat "$(dirname "$0")/../VERSION")}
team=${BLOODSHELF_TEAM_ID:-RBNBVK3YH4}
zip="Bloodshelf-$version-macos-arm64.zip"
dmg="Bloodshelf-$version-macos-arm64.dmg"
fail() { echo "error: $*" >&2; exit 1; }
(cd "$dir" && shasum -a 256 -c "$zip.sha256" "$dmg.sha256")
xcrun stapler validate "$dir/$dmg"
spctl --assess --type open --context context:primary-signature --verbose=2 "$dir/$dmg"
work=$(mktemp -d)
pid=
trap '[ -z "$pid" ] || kill "$pid" 2>/dev/null || true; hdiutil detach -quiet "$work/dmg" 2>/dev/null || hdiutil detach -force -quiet "$work/dmg" 2>/dev/null || true; rm -rf "$work"' EXIT
ditto -x -k "$dir/$zip" "$work/update"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/dmg" "$dir/$dmg"
[ "$(readlink "$work/dmg/Applications")" = /Applications ] || fail "The disk image has no link to /Applications."
diff -qr "$work/dmg/Bloodshelf.app" "$work/update/Bloodshelf.app"
app="$work/update/Bloodshelf.app"
codesign --verify --strict --deep "$app"
for part in "$app" "$app/Contents/Helpers/bloodshelf-server"; do
  details=$(codesign --display --verbose=4 "$part" 2>&1)
  grep -qx "TeamIdentifier=$team" <<< "$details" || fail "$part is not signed by team $team."
  grep -q 'flags=.*(runtime)' <<< "$details" || fail "$part has no hardened runtime."
  grep -q '^Timestamp=' <<< "$details" || fail "$part has no secure timestamp."
done
spctl --assess --type execute --verbose=2 "$app" 2>&1 | tee "$work/spctl.txt"
grep -q 'source=Notarized Developer ID' "$work/spctl.txt" || fail "Gatekeeper does not see a notarized app."
xcrun stapler validate "$app"
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" = "$version" ] || fail "The app is not version $version."
sh "$(dirname "$0")/smoke-server.sh" "$(mkdir "$work/server" && cp "$app/Contents/Helpers/bloodshelf-server" "$work/server/bloodshelf" && cp "$app/Contents/Resources/bloodshelf.wasm" "$app/Contents/Resources/InstrumentSans.woff2" "$work/server/" && echo "$work/server")"
mkdir "$work/home"
HOME="$work/home" "$app/Contents/MacOS/bloodshelf" >"$work/launch.log" 2>&1 &
pid=$!
sleep 10
kill -0 "$pid" 2>/dev/null || { cat "$work/launch.log"; fail "The app stopped in the first 10 seconds."; }
echo "ok: $app"
