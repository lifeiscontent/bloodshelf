#!/bin/sh
# Builds the server and its web app into one directory. Usage: sh build.sh [DIRECTORY]
# The server reads `bootleg.wasm` from its own directory.
set -eu
cd "$(dirname "$0")"
out=${1:-.}
mkdir -p "$out"
blood build bootleg_wasm.bw_call -o "$out/bootleg.wasm" --emit cdylib --target wasm32-unknown-unknown --opt z --lto full
# macOS can refuse a program that was written over an old one.
rm -f "$out/bootleg"
blood build -o "$out/bootleg"
