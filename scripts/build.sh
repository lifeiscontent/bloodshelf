#!/bin/sh
# Builds the server and its web app into one directory. Usage: sh scripts/build.sh [DIRECTORY]
# The default directory is the top of the project.
# The server reads `bootleg.wasm` and the typeface from its own directory.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
out=$(mkdir -p "${1:-$root}" && cd "${1:-$root}" && pwd)
cd "$root"
blood build bootleg_wasm.bw_call -o "$out/bootleg.wasm" --emit cdylib --target wasm32-unknown-unknown --opt z --lto full
cp fonts/InstrumentSans.woff2 "$out/"
# macOS can refuse a program that was written over an old one.
rm -f "$out/bootleg"
blood build -o "$out/bootleg"
