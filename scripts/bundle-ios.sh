#!/bin/sh
# Makes the app for the simulators of iPhone and iPad. Usage: `sh scripts/bundle-ios.sh DIRECTORY`.
# For a real iPhone or iPad: `sh scripts/bundle-ios.sh DIRECTORY phone`. That app has no signature.
set -eu
mkdir -p "$1"
to=$(cd "$1" && pwd)
kind=${2:-simulator}
cd "$(dirname "$0")/../ios"
version=${BLOODSHELF_VERSION:-$(cat ../VERSION)}
app="$to/Bloodshelf.app"
# The toolchain does not contain the Objective-C files of pkg/ui, thus they come from the same version of Blood.
. ../scripts/toolchain.sh
ui="$(cd .. && pwd)/.toolchain/source-$BLOOD_TAG/pkg/ui"
if [ ! -d "$ui" ]; then
    source=${ui%/pkg/ui}
    rm -rf "$source"
    git -c advice.detachedHead=false clone --quiet --depth 1 --branch "v$BLOOD_TAG" --filter blob:none --sparse https://github.com/anomalyco/blood "$source"
    git -C "$source" sparse-checkout set pkg/ui
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ "$kind" = phone ]; then
    sdk=iphoneos target=aarch64-apple-ios clang=arm64-apple-ios17.4 platform=iPhoneOS
else
    sdk=iphonesimulator target=aarch64-apple-ios-simulator clang=arm64-apple-ios17.4-simulator platform=iPhoneSimulator
fi
(cd .. && blood build bloodshelf_ios.main --target $target --emit staticlib --emit-header "$work/BloodApp.h" -o "$work/app.a")
rm -rf "$app"
mkdir -p "$app"
for source in "$PWD/phone.m" "$PWD/../cast/cast.m" "$ui/mac/metal_mac.m"; do
    xcrun --sdk $sdk clang -target $clang -std=gnu2x -fobjc-arc -O2 -I "$work" -I "$ui" -I "$ui/mac" -c "$source" -o "$work/$(basename "$source").o" &
done
wait
xcrun --sdk $sdk clang -target $clang -fobjc-arc "$work"/*.o "$work/app.a" -o "$app/bloodshelf" -dead_strip \
    -framework UIKit -framework AVKit -framework AVFoundation -framework MediaPlayer -framework CoreMedia -framework Metal -framework QuartzCore -framework CoreText \
    -framework CoreGraphics -framework ImageIO -framework CoreVideo -framework IOSurface -framework Network -framework Security -framework Foundation -framework UniformTypeIdentifiers
cp ../fonts/*.ttf ../fonts/OFL.txt "$app/"
# Blood cannot ask the phone which certificates it trusts, thus the app has those of Apple with it.
security find-certificate -a -p /System/Library/Keychains/SystemRootCertificates.keychain >"$app/roots.pem"
(cd .. && blood build bloodshelf_mac.icon.main -o "$work/icon")
"$work/icon" "$work/icon.png"
# The App Store takes only an icon from a catalogue.
mkdir -p "$work/Icon.xcassets/AppIcon.appiconset"
sips -z 1024 1024 "$work/icon.png" --out "$work/Icon.xcassets/AppIcon.appiconset/icon.png" >/dev/null
echo '{"info":{"author":"xcode","version":1}}' >"$work/Icon.xcassets/Contents.json"
echo '{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' \
    >"$work/Icon.xcassets/AppIcon.appiconset/Contents.json"
xcrun actool "$work/Icon.xcassets" --compile "$app" --app-icon AppIcon --platform $sdk --target-device iphone --target-device ipad \
    --minimum-deployment-target 17.4 --output-partial-info-plist "$work/icon.plist" >"$work/actool.log" || { cat "$work/actool.log" >&2; exit 1; }
cat >"$app/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Bloodshelf</string>
<key>CFBundleDisplayName</key><string>Bloodshelf</string>
<key>CFBundleIdentifier</key><string>com.seriouslyseriousllc.bloodshelf</string>
<key>CFBundleExecutable</key><string>bloodshelf</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>${BLOODSHELF_BUILD_NUMBER:-1}</string>
<key>CFBundleSupportedPlatforms</key><array><string>$platform</string></array>
<key>MinimumOSVersion</key><string>17.4</string>
<key>LSRequiresIPhoneOS</key><true/>
<key>ITSAppUsesNonExemptEncryption</key><false/>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>com.seriouslyseriousllc.bloodshelf</string><key>CFBundleURLSchemes</key><array><string>bloodshelf</string></array></dict></array>
<key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
<key>UILaunchScreen</key><dict/>
<key>UIAppFonts</key><array><string>BloodshelfTitle-Bold.ttf</string><string>BloodshelfText-Bold.ttf</string><string>BloodshelfText-Medium.ttf</string><string>BloodshelfText-Regular.ttf</string></array>
<key>UIUserInterfaceStyle</key><string>Dark</string>
<key>UIBackgroundModes</key><array><string>audio</string></array>
<key>UISupportedInterfaceOrientations</key><array><string>UIInterfaceOrientationPortrait</string></array>
<key>UISupportedInterfaceOrientations~ipad</key><array><string>UIInterfaceOrientationPortrait</string><string>UIInterfaceOrientationPortraitUpsideDown</string><string>UIInterfaceOrientationLandscapeLeft</string><string>UIInterfaceOrientationLandscapeRight</string></array>
<key>NSLocalNetworkUsageDescription</key><string>Bloodshelf plays media from the server in your home, and on your TV.</string>
<key>NSBonjourServices</key><array><string>_googlecast._tcp</string></array>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict>
<key>UIApplicationSceneManifest</key><dict>
<key>UIApplicationSupportsMultipleScenes</key><false/>
<key>UISceneConfigurations</key><dict><key>UIWindowSceneSessionRoleApplication</key><array><dict>
<key>UISceneConfigurationName</key><string>Main</string>
<key>UISceneDelegateClassName</key><string>SceneDelegate</string>
</dict></array></dict></dict>
</dict></plist>
PLIST
# The App Store wants to know the tools that made the app.
for fact in "DTPlatformName $sdk" "DTPlatformVersion $(xcrun --sdk $sdk --show-sdk-platform-version)" "DTSDKName $sdk$(xcrun --sdk $sdk --show-sdk-version)" \
    "DTSDKBuild $(xcrun --sdk $sdk --show-sdk-build-version)" "DTPlatformBuild $(xcrun --sdk $sdk --show-sdk-build-version)" "DTCompiler com.apple.compilers.llvm.clang.1_0" \
    "DTXcode $(xcodebuild -version | awk 'NR == 1 { split($2, v, "."); printf "%02d%d%d", v[1], v[2], v[3] }')" "DTXcodeBuild $(xcodebuild -version | awk 'NR == 2 { print $3 }')" "BuildMachineOSBuild $(sw_vers -buildVersion)"; do
    plutil -insert "${fact%% *}" -string "${fact#* }" "$app/Info.plist"
done
/usr/libexec/PlistBuddy -c "Merge $work/icon.plist" "$app/Info.plist" >/dev/null
[ "$kind" = phone ] || codesign --force --sign - "$app" 2>/dev/null
echo "ok: $app"
