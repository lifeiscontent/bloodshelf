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
film="$work/videos/Zebra.2020.mkv"
# The default preset makes B-frames, whose decode order is not their display order.
# The film starts at 10 s in the file, and the page must still show the subtitles on time.
printf '1\n00:00:02,000 --> 00:00:04,500\n<i>Look</i>, a zebra.\n\n2\n00:00:15,000 --> 00:00:16,000\nBye.\n' >"$work/zebra.srt"
ffmpeg -v error -f lavfi -i testsrc2=s=640x360:r=24:d=20 -f lavfi -i sine=330:d=20 -i "$work/zebra.srt" -map 0 -map 1 -map 2 -map 2 -c:v libx264 -g 48 -pix_fmt yuv420p -c:a aac -c:s:0 srt -c:s:1 ass -metadata:s:s:0 language=eng -output_ts_offset 10 "$film"
cp "$work/zebra.srt" "${card%.mp4}.fr.srt"
head -c 5000 "$card" >"$work/videos/broken.mp4"

start
id_of() { sed -E "s/.*\"id\":([0-9]+),\"title\":\"$1\".*/\1/" "$work/items.json"; }
id=$(id_of "The Test Card")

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

# Get the MKV film in segments. The pictures and the sound must be those of the original.
zebra=$(id_of Zebra)
count=$(curl -fs "$url/api/items/$zebra/stream" | grep -o '"start"' | wc -l | tr -d ' ')
[ "$count" -gt 1 ] || { echo "The film has $count segments." >&2; exit 1; }
curl -fs "$url/media/$zebra/init" >"$work/film.mp4"
cp "$work/film.mp4" "$work/last.mp4"
n=0
while [ "$n" -lt "$count" ]; do
    curl -fs "$url/media/$zebra/$n" >"$work/part"
    cat "$work/part" >>"$work/film.mp4"
    n=$((n + 1))
done
cat "$work/part" >>"$work/last.mp4"
sum() { ffmpeg -v error -xerror -i "$1" "$2" "$3" "$4" "$5" -fps_mode passthrough -f md5 -; }
[ "$(sum "$film" -map 0:v -c:v rawvideo)" = "$(sum "$work/film.mp4" -map 0:v -c:v rawvideo)" ] || { echo "The pictures are different." >&2; exit 1; }
[ "$(sum "$film" -map 0:a -c copy)" = "$(sum "$work/film.mp4" -map 0:a -c copy)" ] || { echo "The sound is different." >&2; exit 1; }
sum "$work/last.mp4" -map 0:v -c:v rawvideo >/dev/null
echo "ok: the $count segments have the pictures and the sound of the MKV file"

# The film's sound starts 23 ms before its picture, thus its picture and subtitles are 23 ms late.
vtt() { printf 'WEBVTT\n\n00:00:02.%s --> 00:00:04.%s\n%s, a zebra.\n\n00:00:15.%s --> 00:00:16.%s\nBye.\n' "$1" "$2" "$3" "$1" "$1" >"$work/want.vtt"; }
vtt 023 523 '<i>Look</i>'
curl -fs "$url/media/$zebra/subtitles/t2" | diff "$work/want.vtt" -
vtt 023 523 Look
curl -fs "$url/media/$zebra/subtitles/t3" | diff "$work/want.vtt" -
vtt 000 500 '<i>Look</i>'
curl -fs "$url/media/$id/subtitles/f0" | diff "$work/want.vtt" -
curl -fs "$url/api/items/$id/subtitles" | grep -q '"language":"fr"'
echo "ok: the subtitles of a track and of a file are correct"

curl -fs -X PUT -H 'Content-Type: application/json' -d '{"position_ms":30000}' "$url/api/items/$id/position"
stop
start
# Bloodwright does not compile on a newer Blood. Blood refuses an old pin unless we name it here.
BLOOD_TOOLCHAIN=0.0.23 blood test
