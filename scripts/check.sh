#!/bin/sh
# Runs the checks that need no browser. On Linux, it leaves out the apps of Apple.
set -eu
cd "$(dirname "$0")/.."
if [ "$(uname)" = Darwin ]; then
    blood lint bloodshelf
    blood lint bloodshelf_web
    blood check bloodshelf_mac
    blood check bloodshelf_ios
fi
# A password costs much time on purpose. Without optimization, these tests take seven times as long.
blood test --release
