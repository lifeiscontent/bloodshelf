#!/bin/sh
# Makes the app "Bootleg.app". Usage: `sh bundle.sh [DIRECTORY]`. The default is this directory.
# Set SIGN_AS to the name of a Developer ID certificate to make an app for other computers.
# Without it, the app has a signature that is only good on this computer.
set -eu
to=$(cd "${1:-$(dirname "$0")}" && pwd)
cd "$(dirname "$0")"
app="$to/Bootleg.app"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
blood build bootleg_mac.main -o "$work/bootleg"
sh ../build.sh "$work/server"
blood build bootleg_mac.icon.main -o "$work/icon"
"$work/icon" "$work/icon.png"
mkdir "$work/icon.iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$work/icon.png" --out "$work/icon.iconset/icon_${size}x$size.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$work/icon.png" --out "$work/icon.iconset/icon_${size}x$size@2x.png" >/dev/null
done
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
iconutil -c icns "$work/icon.iconset" -o "$app/Contents/Resources/icon.icns"
cp "$work/bootleg" "$app/Contents/MacOS/bootleg"
# The app starts this server for the directory that the person chooses.
cp "$work/server/bootleg" "$app/Contents/Helpers/bootleg-server"
cp "$work/server/bootleg.wasm" "$app/Contents/Resources/bootleg.wasm"
# The server in the home has no TLS, and macOS does not let an app use such a server without the
# permission `NSAllowsArbitraryLoads`.
cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Bootleg</string>
<key>CFBundleIdentifier</key><string>app.bootleg.mac</string>
<key>CFBundleExecutable</key><string>bootleg</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.entertainment</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Bootleg plays films from the media server in your home.</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict>
</dict></plist>
PLIST
# The signature of the app contains the signature of the server, thus the server comes first.
for part in "$app/Contents/Helpers/bootleg-server" "$app"; do
    if [ -n "${SIGN_AS:-}" ]; then
        codesign --force --sign "$SIGN_AS" --options runtime --timestamp "$part"
    else
        codesign --force --sign - "$part" 2>/dev/null
    fi
done
echo "ok: $app"
