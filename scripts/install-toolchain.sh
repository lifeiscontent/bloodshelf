#!/usr/bin/env bash
# Downloads the pinned Blood, checks its hash, and puts it in .toolchain/<version>. On GitHub, it also
# adds Blood to the PATH of the next steps. Usage: scripts/install-toolchain.sh
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/toolchain.sh
grep -q "toolchain: \"$BLOOD_TAG\"" workspace.blood || { echo "workspace.blood does not use Blood $BLOOD_TAG." >&2; exit 1; }
case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) arch=macos-arm64 expected=$BLOOD_MACOS_TAR_SHA256 ;;
  Linux/x86_64) arch=linux-x86_64 expected=$BLOOD_LINUX_TAR_SHA256 ;;
  Linux/aarch64 | Linux/arm64) arch=linux-arm64 expected=$BLOOD_LINUX_ARM64_TAR_SHA256 ;;
  *) echo "There is no Blood for $(uname -s)/$(uname -m)." >&2; exit 2 ;;
esac
home="$PWD/.toolchain/$BLOOD_TAG"
if [ ! -x "$home/blood" ]; then
  mkdir -p .toolchain
  stage=$(mktemp -d .toolchain/.install.XXXXXX)
  trap 'chmod -R u+w "$stage" 2>/dev/null || true; rm -rf "$stage"' EXIT
  name="blood-$BLOOD_TAG-$arch.tar.gz"
  curl -fsSL --retry 3 --retry-delay 2 "https://github.com/anomalyco/blood/releases/download/v$BLOOD_TAG/$name" -o "$stage/$name"
  if command -v sha256sum >/dev/null; then sum=sha256sum; else sum="shasum -a 256"; fi
  printf '%s  %s\n' "$expected" "$stage/$name" | $sum -c -
  mkdir "$stage/blood"
  tar -xzf "$stage/$name" -C "$stage/blood"
  mv "$stage/blood" "$home"
fi
[ -z "${GITHUB_PATH:-}" ] || echo "$home" >> "$GITHUB_PATH"
echo "ok: $home/blood"
