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
anomalyco/blood-p2p 41 Our issue 19: speed over a long distance. Update the pinned version.
anomalyco/blood-p2p 42 Our issue 19: update the pinned version.
LIST
exit $ready
