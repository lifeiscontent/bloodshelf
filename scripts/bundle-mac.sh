#!/bin/sh
# Makes the app "Bootleg.app". Usage: `sh scripts/bundle-mac.sh DIRECTORY`.
# The signature of this app is only good on this computer. See scripts/release-mac.sh for a different one.
set -eu
to=$(mkdir -p "$1" && cd "$1" && pwd)
cd "$(dirname "$0")/.."
version=${BOOTLEG_VERSION:-$(cat VERSION)}
app="$to/Bootleg.app"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
blood build bootleg_mac.main -o "$work/bootleg"
sh scripts/build.sh "$work/server"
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
cp "$work/server/bootleg.wasm" "$work/server/InstrumentSans.woff2" fonts/*.ttf fonts/OFL.txt "$app/Contents/Resources/"
# The server in the home has no TLS, and macOS does not let an app use such a server without the
# permission `NSAllowsArbitraryLoads`.
cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Bootleg</string>
<key>CFBundleIdentifier</key><string>app.bootleg.mac</string>
<key>CFBundleExecutable</key><string>bootleg</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>${BOOTLEG_BUILD_NUMBER:-1}</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.entertainment</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Bootleg plays films from the media server in your home.</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict>
</dict></plist>
PLIST
# The signature of the app contains the signature of the server, thus the server comes first.
codesign --force --sign - "$app/Contents/Helpers/bootleg-server" 2>/dev/null
codesign --force --sign - "$app" 2>/dev/null
echo "ok: $app"
