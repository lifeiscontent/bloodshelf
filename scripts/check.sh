#!/bin/sh
# Runs the checks that need no browser. On Linux, it leaves out the apps of Apple.
set -eu
cd "$(dirname "$0")/.."
if [ "$(uname)" = Darwin ]; then
    blood lint bootleg
    blood lint bootleg_web
    blood check bootleg_mac
    blood check bootleg_ios
fi
blood test
