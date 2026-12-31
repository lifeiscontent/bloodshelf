#!/bin/sh
# Tests the built server from end to end. Run `blood build -o ./blood_media` first.
# This script needs ffmpeg, curl and blood-browser. Set BLOODWRIGHT_CHROME if blood-browser is
# not on the PATH.
set -eu
cd "$(dirname "$0")"
server=$(cd .. && pwd)/blood_media
url=http://127.0.0.1:8667
work=$(mktemp -d)
pid=
stop() { [ -z "$pid" ] || { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; } || :; pid=; }
trap 'stop; rm -rf "$work"' EXIT
start() {
    "$server" --port 8667 --database "$work/library.db" "$work/videos" &
    pid=$!
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        kill -0 "$pid" || exit 1
        curl -fs "$url/api/items" >"$work/items.json" && return
        sleep 0.3
    done
    echo "The server did not start." >&2; exit 1
}

mkdir -p "$work/videos/Shows" shots
card="$work/videos/The.Test.Card.1999.720p.mp4"
ffmpeg -v error -f lavfi -i testsrc2=s=1280x720:r=30:d=60 -f lavfi -i sine=440:d=60 -c:v libx264 -preset ultrafast -b:v 3M -pix_fmt yuv420p -c:a aac "$card"
ffmpeg -v error -f lavfi -i testsrc=s=640x360:r=24:d=5 -c:v libx264 -preset ultrafast -pix_fmt yuv420p "$work/videos/Shows/Fractal.S01E02.mp4"
head -c 5000 "$card" >"$work/videos/broken.mp4"

start
id=$(sed -E 's/.*"id":([0-9]+),"title":"The Test Card".*/\1/' "$work/items.json")

# Get the file in windows, as a player does, and compare it with the original.
size=$(wc -c <"$card" | tr -d ' ')
at=0
: >"$work/copy"
while [ "$at" -lt "$size" ]; do
    curl -fs -H "Range: bytes=$at-" "$url/media/$id" >>"$work/copy"
    next=$(wc -c <"$work/copy" | tr -d ' ')
    [ "$next" -gt "$at" ] || { echo "The stream stopped at $at." >&2; exit 1; }
    at=$next
done
cmp "$card" "$work/copy"
echo "ok: the stream is the same as the file ($size bytes)"

# Decode each frame over HTTP.
frames=$(ffmpeg -v error -xerror -i "$url/media/$id" -map 0:v -f null -progress - - | sed -n 's/^frame=//p' | tail -1)
[ "$frames" = 1800 ] || { echo "ffmpeg decoded '$frames' frames, not 1800." >&2; exit 1; }
echo "ok: ffmpeg decoded 1800 frames over HTTP"

curl -fs -X PUT -H 'Content-Type: application/json' -d '{"position_ms":30000}' "$url/api/items/$id/position"
stop
start
# Bloodwright does not compile on a newer Blood. Blood refuses an old pin unless we name it here.
BLOOD_TOOLCHAIN=0.0.23 blood test
