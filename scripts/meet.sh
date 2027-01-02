#!/bin/sh
# Proves that two programs find each other at the meeting place and carry a file between them. The makers of the meeting
# place can change its format at each time, and then the apps do not find their servers from a different home.
# Usage: `sh scripts/meet.sh [PLACE]`.
set -eu
cd "$(dirname "$0")/.."
. scripts/toolchain.sh
place=${1:-$(sed -n 's/.*MEETING_PLACE: str = "\(.*\)"/\1/p' away/away.blood)}
work=$(mktemp -d)
sides=
trap 'for p in $sides; do kill "$p" 2>/dev/null || true; done; rm -rf "$work"' EXIT
blood build bloodshelf_away.line.main -o "$work/line"
mkdir "$work/files"
dd if=/dev/urandom of="$work/files/file" bs=65536 count=16 2>/dev/null
python3 -m http.server --bind 127.0.0.1 --directory "$work/files" 18701 >/dev/null 2>&1 & sides="$sides $!"
"$work/line" serve "$place" 18701 & sides="$sides $!"
"$work/line" reach "$place" 18702 & sides="$sides $!"
for try in 1 2 3 4; do
    sleep 2
    if curl -sf --max-time 20 -o "$work/got" http://127.0.0.1:18702/file && cmp -s "$work/got" "$work/files/file"; then
        echo "ok: $place"
        exit 0
    fi
done
echo "error: the two sides did not meet at $place" >&2
exit 1
