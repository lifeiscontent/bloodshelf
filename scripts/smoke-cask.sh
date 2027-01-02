#!/usr/bin/env bash
# Installs an app with the Homebrew cask, starts it, and removes it again. Usage: scripts/smoke-cask.sh Bloodshelf.app
# It changes the Homebrew of this computer, thus use it only on a computer for tests.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
app=$(cd "$1" && pwd)
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
work=$(mktemp -d)
tap=bloodshelf-test/tap
pid=
trap '[ -z "$pid" ] || kill "$pid" 2>/dev/null || true; brew untap --force "$tap" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_FROM_API=1
mkdir "$work/image" "$work/apps"
ditto "$app" "$work/image/Bloodshelf.app"
image="$work/Bloodshelf-$version-macos-arm64.dmg"
hdiutil create -quiet -fs APFS -format ULFO -volname Bloodshelf -srcfolder "$work/image" "$image"
brew tap-new --no-git "$tap" >/dev/null
casks="$(brew --repo "$tap")/Casks"
# First the cask as people get it, for the style. Then the same one with the local file.
bash "$here/.github/release/render-cask.sh" "$here/packaging/homebrew/bloodshelf.rb" "$version" \
  "https://github.com/seriouslyseriousllc/bloodshelf/releases/download/v$version/$(basename "$image")" "$image" "$casks/bloodshelf.rb"
if brew trust --help >/dev/null 2>&1; then brew trust "$tap"; fi
brew style --cask "$tap/bloodshelf"
bash "$here/.github/release/render-cask.sh" "$here/packaging/homebrew/bloodshelf.rb" "$version" "file://$image" "$image" "$casks/bloodshelf.rb"
brew install --cask --appdir="$work/apps" "$tap/bloodshelf"
# This app has no signature of Apple.
xattr -dr com.apple.quarantine "$work/apps/Bloodshelf.app"
mkdir "$work/home"
HOME="$work/home" "$work/apps/Bloodshelf.app/Contents/MacOS/bloodshelf" >"$work/log" 2>&1 &
pid=$!
sleep 8
kill -0 "$pid" 2>/dev/null || { cat "$work/log"; echo "error: the app stopped" >&2; exit 1; }
kill "$pid"; pid=
brew uninstall --cask "$tap/bloodshelf"
[ ! -e "$work/apps/Bloodshelf.app" ] || { echo "error: the app is still there" >&2; exit 1; }
echo "ok: the cask installs and removes Bloodshelf $version"
