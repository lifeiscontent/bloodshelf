#!/bin/sh
# Make the film "Drop": the score with Bonesaw, the pictures with Bloodshot.
# Usage: sh films/render.sh OUTPUT.mp4
# A scene that is already in the work folder is not made again. Delete its file to make it again.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
bloodshot=${BLOODSHOT:-$HOME/GitHub/anomalyco/bloodshot}
bonesaw=${BONESAW:-$HOME/GitHub/lifeiscontent/bonesaw/bonesaw}
out=$1
work=${FILM_WORK:-$bloodshot/target/drop-scenes}

mkdir -p "$work" "$bloodshot/target"
"$bonesaw" render "$here/drop.saw" -o "$bloodshot/target/drop.wav"
cp "$here/drop.blood" "$bloodshot/src/examples/flagship/drop.blood"
cd "$bloodshot"
./scripts/bloodshot verify drop

# The cuts are at frames 320 and 640.
export BLOODSHOT_DENOISE=oidn
: > "$work/list.txt"
for scene in "one 0 320" "row 320 640" "wall 640 1080"; do
    set -- $scene
    if [ ! -f "$work/$1.mp4" ]; then
        ./target/drop -o "$work/part.mp4" --from "f$2" --to "f$3"
        mv "$work/part.mp4" "$work/$1.mp4"
    fi
    echo "file '$work/$1.mp4'" >> "$work/list.txt"
done
ffmpeg -v error -y -f concat -safe 0 -i "$work/list.txt" -i target/drop.wav \
    -map 0:v -map 1:a -c:v copy -c:a aac -b:a 256k -shortest -movflags +faststart "$out"
