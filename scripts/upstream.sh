#!/bin/sh
# Shows the changes in other projects that Bloodshelf waits for. The result is an error when one of them is merged
# or closed: then do the work of its line, and remove the line. Usage: `sh scripts/upstream.sh`. It needs `gh`.
set -eu
ready=0
# Each line: the project, the number of the pull request or the issue, and what to do when it is done.
while read -r project number work; do
    [ -n "$project" ] || continue
    state=$(gh api "repos/$project/issues/$number" --jq .state)
    if [ "$state" = open ]; then
        echo "waits  $project#$number"
    else
        echo "READY  $project#$number: $work"
        ready=1
    fi
done <<'LIST'
HarjjotSinghh/bloodmpeg 1 Pin the codecs to bloodmpeg again, when 4 and 5 are also merged.
HarjjotSinghh/bloodmpeg 4 Pin the codecs to bloodmpeg again, when 1 and 5 are also merged.
HarjjotSinghh/bloodmpeg 5 Pin the codecs to bloodmpeg again, when 1 and 4 are also merged.
anomalyco/blood-web 146 Our issues 2, 16 and 21: control the sound and the film in the web app.
anomalyco/blood-web 162 Our issue 1: play more files in the web app.
anomalyco/blood-web 163 Our issue 3: full screen in the web app.
anomalyco/blood-web 174 Our issue 14: add films in the web app.
anomalyco/blood-web 186 Our issue 15: ask the browser what it can play.
anomalyco/blood-web 187 Our issue 16: media keys in the web app.
anomalyco/blood-web 188 Our issue 16: AirPlay and Cast in the web app.
anomalyco/blood-p2p 54 Pin blood-p2p to anomalyco, if a path with 1 % loss carries at least 2 MB/s.
anomalyco/blood 15259 Write the age rule of `library.blood` with BETWEEN, if that is simpler.
anomalyco/blood 15260 Remove our `blood_ui_font` from `ios/phone.m`.
anomalyco/blood 2827 Our issue 6: write the rectangles of the views next to each picture of `mac/shots.blood`.
anomalyco/blood 13604 Set the options of the SSDP port in `dlna_find.blood` with std, and not with `Sockets.set`.
anomalyco/blood 315 Give each DLNA player its own line in "Playing now": use its address in place of `DLNA_DEVICE`.
8bury/remux.blood 1 Use `Track.turn` in place of our own code in `turn.blood`.
8bury/remux.blood 2 Pin remux.blood to 8bury again, also in `demo/package.blood`.
LIST
# The next version of Blood has the packages `crypto` and `dtls` that blood-p2p needs.
newest=$(gh api repos/anomalyco/blood/git/matching-refs/tags/v --jq '[.[].ref | ltrimstr("refs/tags/v") | split(".") | map(tonumber? // 0)] | max | map(tostring) | join(".")')
if [ "$newest" = 0.0.30 ]; then
    echo "waits  the next version of Blood"
else
    echo "READY  Blood $newest: use its own crypto and dtls, and pin blood-web to anomalyco again."
    ready=1
fi
exit $ready
