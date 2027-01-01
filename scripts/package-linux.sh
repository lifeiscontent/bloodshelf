#!/bin/sh
# Makes bootleg-<version>-linux-x64.tar.gz in DIRECTORY. Usage: scripts/package-linux.sh DIRECTORY
set -eu
out=$(mkdir -p "$1" && cd "$1" && pwd)
cd "$(dirname "$0")/.."
name="bootleg-${BOOTLEG_VERSION:-$(cat VERSION)}-linux-x64"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sh scripts/build.sh "$work/$name"
cp LICENSE README.md "$work/$name/"
cp fonts/OFL.txt "$work/$name/InstrumentSans-LICENSE.txt"
tar -czf "$out/$name.tar.gz" -C "$work" "$name"
echo "ok: $out/$name.tar.gz"
