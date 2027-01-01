#!/bin/sh
# Makes bloodshelf-<version>-linux-<processor>.tar.gz in DIRECTORY, and its hash. Usage: scripts/package-linux.sh DIRECTORY
set -eu
out=$(mkdir -p "$1" && cd "$1" && pwd)
cd "$(dirname "$0")/.."
case "$(uname -m)" in aarch64 | arm64) cpu=arm64 ;; *) cpu=x64 ;; esac
name="bloodshelf-${BLOODSHELF_VERSION:-$(cat VERSION)}-linux-$cpu"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sh scripts/build.sh "$work/$name"
cp LICENSE README.md scripts/install.sh "$work/$name/"
cp fonts/OFL.txt "$work/$name/InstrumentSans-LICENSE.txt"
tar -czf "$out/$name.tar.gz" -C "$work" "$name"
(cd "$out" && { sha256sum "$name.tar.gz" 2>/dev/null || shasum -a 256 "$name.tar.gz"; } >"$name.tar.gz.sha256")
echo "ok: $out/$name.tar.gz"
