#!/bin/sh
# Runs the checks that need no browser. On Linux, it leaves out the apps of Apple.
set -eu
cd "$(dirname "$0")/.."
# The apps have one scale for the text and the corners. A corner of less than 3 points belongs to a thin line.
if grep -nE 'face\([A-Z]+, [0-9]|radius: ([3-9]|[1-9][0-9])' client/*.blood; then
    echo "error: use a size from client/tokens.blood" >&2
    exit 1
fi
if [ "$(uname)" = Darwin ]; then
    # With antenna.blood, the lint of Blood 0.0.30 also refuses packages that the check accepts. The cause is the same
    # as in https://github.com/anomalyco/blood/issues/417. The check and the tests still look at that file.
    blood lint $(ls ./*.blood | grep -v -e '/antenna.blood$' -e '/package.blood$' -e '/workspace.blood$')
    blood lint bloodshelf_web
    blood lint dts
    blood lint truehd
    blood lint wma
    blood lint wmv
    blood lint vp6
    blood lint dv
    blood lint wavpack
    blood lint ape
    blood lint tta
    blood lint dsd
    blood lint mpc
    blood lint shn
    blood lint voice
    blood lint subpics
    blood lint away
    blood lint demo
    blood check bloodshelf_cast
    blood check bloodshelf_away
    blood check bloodshelf_away.line
    blood check bloodshelf_mac
    blood check bloodshelf_ios
fi
# A password costs much time on purpose. Without optimization, these tests take seven times as long.
blood test --release
