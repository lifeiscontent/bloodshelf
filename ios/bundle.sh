#!/bin/sh
# Makes the app for the iPhone simulator. Usage: `sh bundle.sh DIRECTORY`.
# For a real iPhone: `sh bundle.sh DIRECTORY phone`. That app has no signature.
set -eu
mkdir -p "$1"
to=$(cd "$1" && pwd)
kind=${2:-simulator}
cd "$(dirname "$0")"
app="$to/Blood Media.app"
ui=${BLOOD_UI:-$HOME/GitHub/anomalyco/blood/pkg/ui}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ "$kind" = phone ]; then
    sdk=iphoneos target=aarch64-apple-ios clang=arm64-apple-ios17.4 platform=iPhoneOS
else
    sdk=iphonesimulator target=aarch64-apple-ios-simulator clang=arm64-apple-ios17.4-simulator platform=iPhoneSimulator
fi
(cd .. && blood build media_ios.main --target $target --emit staticlib --emit-header "$work/BloodApp.h" -o "$work/app.a")
rm -rf "$app"
mkdir -p "$app"
for source in "$PWD/phone.m" "$ui/mac/metal_mac.m"; do
    xcrun --sdk $sdk clang -target $clang -std=gnu2x -fobjc-arc -O2 -I "$work" -I "$ui" -I "$ui/mac" -c "$source" -o "$work/$(basename "$source").o" &
done
wait
xcrun --sdk $sdk clang -target $clang -fobjc-arc "$work"/*.o "$work/app.a" -o "$app/blood-media" -dead_strip \
    -framework UIKit -framework AVKit -framework AVFoundation -framework CoreMedia -framework Metal -framework QuartzCore -framework CoreText \
    -framework CoreGraphics -framework ImageIO -framework CoreVideo -framework IOSurface -framework Foundation -framework UniformTypeIdentifiers
(cd .. && blood build media_mac.icon.main -o "$work/icon")
"$work/icon" "$work/icon.png"
for size in 120 180; do sips -z $size $size "$work/icon.png" --out "$app/icon$size.png" >/dev/null; done
mv "$app/icon120.png" "$app/icon@2x.png"
mv "$app/icon180.png" "$app/icon@3x.png"
cat >"$app/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Blood Media</string>
<key>CFBundleDisplayName</key><string>Blood Media</string>
<key>CFBundleIdentifier</key><string>media.blood.phone</string>
<key>CFBundleExecutable</key><string>blood-media</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleSupportedPlatforms</key><array><string>$platform</string></array>
<key>CFBundleIconFiles</key><array><string>icon</string></array>
<key>MinimumOSVersion</key><string>17.4</string>
<key>LSRequiresIPhoneOS</key><true/>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UILaunchScreen</key><dict/>
<key>UIUserInterfaceStyle</key><string>Dark</string>
<key>UIBackgroundModes</key><array><string>audio</string></array>
<key>UISupportedInterfaceOrientations</key><array><string>UIInterfaceOrientationPortrait</string></array>
<key>NSLocalNetworkUsageDescription</key><string>Blood Media plays films from the media server in your home.</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict>
<key>UIApplicationSceneManifest</key><dict>
<key>UIApplicationSupportsMultipleScenes</key><false/>
<key>UISceneConfigurations</key><dict><key>UIWindowSceneSessionRoleApplication</key><array><dict>
<key>UISceneConfigurationName</key><string>Main</string>
<key>UISceneDelegateClassName</key><string>SceneDelegate</string>
</dict></array></dict></dict>
</dict></plist>
PLIST
[ "$kind" = phone ] || codesign --force --sign - "$app" 2>/dev/null
echo "ok: $app"
