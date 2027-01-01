#!/bin/sh
# Tests the built server from end to end. Run `blood build -o ./blood_media` first.
# This script needs bmpeg (https://github.com/HarjjotSinghh/bloodmpeg) and blood-browser. Set
# BMPEG and BLOODWRIGHT_CHROME if they are not on the PATH.
set -eu
cd "$(dirname "$0")"
server=$(cd .. && pwd)/blood_media
bmpeg=${BMPEG:-bmpeg}
url=http://127.0.0.1:8667
private=http://127.0.0.1:8668
work=$(mktemp -d)
pid=
private_pid=
stop() { [ -z "$pid" ] || { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; } || :; pid=; }
trap 'stop; [ -z "$private_pid" ] || kill "$private_pid"; rm -rf "$work"' EXIT
(cd client && blood build -o "$work/client")
# The Mac app builds while the videos are made.
mac=
[ "$(uname)" != Darwin ] || { (cd ../mac && blood build media_mac.shots.main -o "$work/mac") & mac=$!; }
get() { "$work/client" get "$url$1"; }
start() {
    "$server" --port 8667 --database "$work/library.db" "$work/videos" &
    pid=$!
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        kill -0 "$pid" || exit 1
        get /api/items >"$work/items.json" 2>/dev/null && return
        sleep 0.3
    done
    echo "The server did not start." >&2; exit 1
}

mkdir -p "$work/videos/Shows" shots
card="$work/videos/The.Test.Card.1999.720p.mp4"
film="$work/videos/Zebra.2020.mkv"
"$bmpeg" -v error -f lavfi -i testsrc2=s=1280x720:r=10:d=60 -f lavfi -i sine=440:d=60 -c:v libx264 -preset ultrafast -b:v 3M -pix_fmt yuv420p -c:a aac "$card" &
making_card=$!
"$bmpeg" -v error -f lavfi -i testsrc=s=640x360:r=24:d=5 -c:v libx264 -preset ultrafast -pix_fmt yuv420p "$work/videos/Shows/Fractal.S01E02.mp4"
# The default preset makes B-frames, whose decode order is not their display order.
"$bmpeg" -v error -f lavfi -i testsrc2=s=640x360:r=24:d=20 -f lavfi -i sine=330:d=20 -c:v libx264 -g 48 -pix_fmt yuv420p -c:a aac "$film"
"$bmpeg" -v error -f lavfi -i testsrc2=s=1280x720:r=24:d=8 -c:v libx265 -pix_fmt yuv420p "$work/videos/Harbor.mkv"
wait "$making_card"
# This film starts at 10 s in the file, and its sound starts 23 ms before its picture.
cp late.mkv "$work/videos/Zulu.mkv"
cp tongues.mkv "$work/videos/Tongues.mkv"
printf '1\n00:00:01,000 --> 00:00:02,500\n<i>Look</i>, a zebra.\n' >"${card%.mp4}.fr.srt"
"$bmpeg" -v error -f lavfi -i testsrc=s=320x480:r=1:d=1 -frames:v 1 "${card%.mp4}-poster.png"
printf '<movie><plot>Bars &amp; tones.</plot></movie>' >"${card%.mp4}.nfo"
head -c 5000 "$card" >"$work/videos/broken.mp4"

start
id_of() { sed -E "s/.*\"id\":([0-9]+),\"title\":\"$1\".*/\1/" "$work/items.json"; }
id=$(id_of "The Test Card")

"$work/client" copy "$url/media/$id" >"$work/copy"
cmp "$card" "$work/copy"
echo "ok: the stream is the same as the file ($(wc -c <"$card" | tr -d ' ') bytes)"

# Get the MKV film in segments. The pictures and the sound must be those of the original.
zebra=$(id_of Zebra)
count=$(get "/api/items/$zebra/stream" | grep -o '"start"' | wc -l | tr -d ' ')
[ "$count" -gt 1 ] || { echo "The film has $count segments." >&2; exit 1; }
get "/media/$zebra/init" >"$work/film.mp4"
n=0
while [ "$n" -lt "$count" ]; do
    get "/media/$zebra/$n" >>"$work/film.mp4"
    n=$((n + 1))
done
for copy in "$film" "$work/film.mp4"; do
    "$bmpeg" -v error -i "$copy" -map 0:v "$copy.y4m"
    "$bmpeg" -v error -i "$copy" -vn -c:a copy "$copy.aac"
done
# The first line has the frame rate, which bmpeg estimates. The pictures come after it.
tail -n +2 "$film.y4m" >"$work/pictures"
tail -n +2 "$work/film.mp4.y4m" | cmp "$work/pictures" -
cmp "$film.aac" "$work/film.mp4.aac"
rm "$film.y4m" "$film.aac"
echo "ok: the $count segments have the pictures and the sound of the MKV file"

# The page must show the subtitles on time, whether they come from a track or a file.
vtt() { printf 'WEBVTT\n\n00:00:01.%s --> 00:00:02.%s\n%s, a zebra.\n' "$1" "$2" "$3"; }
zulu=$(id_of Zulu)
[ "$(get "/media/$zulu/subtitles/t2")" = "$(vtt 023 523 '<i>Look</i>')" ]
[ "$(get "/media/$zulu/subtitles/t3")" = "$(vtt 023 523 Look)" ]
[ "$(get "/media/$id/subtitles/f0")" = "$(vtt 000 500 '<i>Look</i>')" ]
get "/api/items/$id/subtitles" | grep -q '"language":"fr"'
echo "ok: the subtitles of a track and of a file are correct"

# This film has AC-3 sound in English and AAC sound in French. The server must convert the AC-3
# sound, and the joined parts must have the length of the film: 12 s at 48000 Hz.
tongues=$(id_of Tongues)
get "/api/items/$tongues/stream" >"$work/stream.json"
grep -q '"language":"eng".*"converts":true.*"language":"fre\?[a-z]*"' "$work/stream.json"
count=$(grep -o '"start"' "$work/stream.json" | wc -l | tr -d ' ')
get "/media/$tongues/aac/1/init" >"$work/sound.mp4"
n=0
while [ "$n" -lt "$count" ]; do
    get "/media/$tongues/aac/1/$n" >>"$work/sound.mp4"
    n=$((n + 1))
done
"$bmpeg" -v error -i "$work/sound.mp4" -c:a pcm_s16le "$work/sound.wav"
bytes=$(wc -c <"$work/sound.wav" | tr -d ' ')
[ "$bytes" -gt 2300000 ] && [ "$bytes" -lt 2320000 ] || { echo "The converted sound has $bytes bytes." >&2; exit 1; }
echo "ok: the server converts AC-3 sound"

# Players that are not a web page read this list. Each address in it must work.
get "/media/$tongues/film.m3u8" >"$work/film.m3u8"
grep -q 'LANGUAGE="eng",DEFAULT=YES' "$work/film.m3u8"
for list in picture/list.m3u8 sound/1/list.m3u8 sound/2/list.m3u8; do
    grep -q "$list" "$work/film.m3u8"
    get "/media/$tongues/$list" >"$work/list.m3u8"
    for part in $(grep -v '^#' "$work/list.m3u8") init.mp4; do
        get "/media/$tongues/${list%list.m3u8}$part" >"$work/part"
        [ -s "$work/part" ]
    done
done
echo "ok: the HLS lists and all their parts are there"

# The server must make the pictures smaller, and change HEVC to H.264. The joined pieces must have all
# pictures of the film, and a picture from the middle must be the correct one.
get "/media/$id/film.m3u8" | grep -q 'RESOLUTION=854x480'
for title in "The Test Card" Harbor; do
    film_id=$(id_of "$title")
    get "/media/$film_id/converted/480/list.m3u8" >"$work/list.m3u8"
    get "/media/$film_id/converted/480/init.mp4" >"$work/small.mp4"
    for part in $(grep -v '^#' "$work/list.m3u8"); do get "/media/$film_id/converted/480/$part" >>"$work/small.mp4"; done
    "$bmpeg" -v error -y -i "$work/small.mp4" "$work/small.y4m"
    # Each picture of 854x480 has 614880 bytes and a line with "FRAME".
    bytes=$(wc -c <"$work/small.y4m" | tr -d ' ')
    case $title in Harbor) pictures=192;; *) pictures=600;; esac
    [ $((bytes / 614886)) -eq "$pictures" ] || { echo "$title has $((bytes / 614886)) converted pictures." >&2; exit 1; }
done
# The clock of the test picture is in the upper left corner. It must be the same as in the original.
"$bmpeg" -v error -ss 5 -i "$work/videos/Harbor.mkv" -frames:v 1 -vf scale=854:480 "$work/before.ppm"
"$bmpeg" -v error -ss 5 -i "$work/small.mp4" -frames:v 1 "$work/after.ppm"
different=$(cmp -l "$work/before.ppm" "$work/after.ppm" | awk '{ a = 0; b = 0; for (i = 1; i <= 3; i++) { a = a * 8 + substr(sprintf("%03d", $2), i, 1); b = b * 8 + substr(sprintf("%03d", $3), i, 1) } if (a - b > 60 || b - a > 60) n++ } END { print n + 0 }')
[ "$different" -lt 12000 ] || { echo "The converted picture has $different wrong samples." >&2; exit 1; }
rm "$work/small.y4m"
echo "ok: the server converts pictures"

# A video without artwork shows one of its own frames. The colours must be those of the video: this
# film is HD, whose colours are not those of a JPEG file.
get "/media/$id/still/12" >"$work/still.jpg"
"$bmpeg" -v error -i "$work/still.jpg" "$work/still.ppm"
[ "$(head -n 2 "$work/still.ppm" | tr '\n' ' ')" = "P6 320 180 " ]
# The second bar is green. A browser shows its level as 216, and the numbers of BT.601 give 255.
green=$(tail -c +15 "$work/still.ppm" | od -An -tu1 -j $(((60 * 320 + 80) * 3 + 2)) -N 1 | tr -d ' ')
[ "$green" -gt 205 ] && [ "$green" -lt 230 ] || { echo "The green of the frame is $green." >&2; exit 1; }
echo "ok: the server takes a frame out of a video"

# The running server must find a new file and lose a removed file.
wait_for() {
    n=0
    until get /api/items | grep -q "$1"; do
        n=$((n + 1)); [ "$n" -lt 45 ] || { echo "The library does not show $1." >&2; exit 1; }
        sleep 1
    done
}
cp late.mkv "$work/videos/Newcomer.mkv"
wait_for '"title":"Newcomer"'
rm "$work/videos/Newcomer.mkv"
n=0
while get /api/items | grep -q '"title":"Newcomer"'; do
    n=$((n + 1)); [ "$n" -lt 45 ] || { echo "The library still shows a removed file." >&2; exit 1; }
    sleep 1
done
echo "ok: the running server follows the changes in the directory"

# A server that other devices can use needs an owner first. Its output has the code for the owner.
"$server" --lan --port 8668 --database "$work/private.db" "$work/videos" 2>"$work/private.log" &
private_pid=$!
n=0
until grep -q '#setup=' "$work/private.log"; do
    n=$((n + 1)); [ "$n" -lt 50 ] || { echo "The server shows no setup link." >&2; exit 1; }
    sleep 0.2
done
if "$work/client" get "$private/api/home" >/dev/null 2>&1; then
    echo "The server opened to the network without an account." >&2; exit 1
fi
code=$(sed -n 's/.*#setup=//p' "$work/private.log")
MEDIA_COOKIE=$("$work/client" enter "$private/api/setup" "{\"token\":\"$code\",\"name\":\"Ada\",\"password\":\"correct-horse\"}")
"$work/client" put "$private/api/me/pin" '{"password":"correct-horse","pin":"2468"}' 2>/dev/null && { echo "A stranger changed a PIN." >&2; exit 1; }
export MEDIA_COOKIE
"$work/client" put "$private/api/me/pin" '{"password":"correct-horse","pin":"2468"}'
"$work/client" enter "$private/api/people" '{"name":"Kid"}'
echo "ok: a server on the network needs an owner"

# The Mac app signs in. Then it starts again, and must not need the password again. It plays the film for
# some seconds, goes 30 s forward, and leaves the player. The film must have its true colours, and the
# server must know the position.
if [ -n "$mac" ]; then
    wait "$mac"
    "$work/client" get "$private/api/items" >"$work/private.json"
    private_id() { sed -E "s/.*\"id\":([0-9]+),\"title\":\"$1\".*/\1/" "$work/private.json"; }
    film_id=$(private_id "The Test Card")
    fractal=$(private_id Fractal)
    export SHOTS_SETTINGS="$work/kept/settings.json"
    SHOTS_NAME=Ada SHOTS_PASSWORD=correct-horse "$work/mac" localhost:8668 shots "$fractal" "$film_id"
    [ "$(ls -ld "$work/kept" | cut -c 1-10)" = "drwx------" ]
    rm -f shots/player.png
    "$work/mac" "" shots "$fractal" "$film_id"
    "$bmpeg" -v error -i shots/player.png "$work/player.ppm"
    set -- $(sed -n 2p "$work/player.ppm" | tr -d '\000')
    head=$(head -n 3 "$work/player.ppm" | wc -c)
    # This point is in the second bar, which is green.
    at=$((head + ($2 * 2 / 5 * $1 + $1 / 4) * 3 + 1))
    green=$(od -An -tu1 -j "$at" -N 1 "$work/player.ppm" | tr -d ' ')
    [ "$green" -gt 205 ] && [ "$green" -lt 230 ] || { echo "The green in the Mac app is $green." >&2; exit 1; }
    "$work/client" get "$private/api/items" >"$work/private.json"
    saved=$(sed -E "s/.*\"id\":$film_id,[^}]*\"position_ms\":([0-9]+).*/\1/" "$work/private.json")
    [ "$saved" -gt 30000 ] && [ "$saved" -lt 40000 ] || { echo "The Mac app saved the position $saved." >&2; exit 1; }
    # The app changed to the child, and went back with the PIN.
    SHOTS_PIN=2468 "$work/mac" "" shots "$fractal" "$film_id"
    grep -q '"person":1' "$SHOTS_SETTINGS"
    echo "ok: the Mac app signs in, plays a film, saves its position and changes the person"
fi
unset MEDIA_COOKIE

"$work/client" put "$url/api/items/$id/position" '{"position_ms":30000}'
stop
start
# Bloodwright does not compile on a newer Blood. Blood refuses an old pin unless we name it here. An old
# Blood cannot read the workspace file above this directory, thus the tests run from a copy.
mkdir -p "$work/pages/shots"
cp package.blood package.lock ./*_tests.blood "$work/pages"
result=0
(cd "$work/pages" && BLOOD_TOOLCHAIN=0.0.23 blood test) || result=$?
cp "$work"/pages/shots/* shots/
exit "$result"
