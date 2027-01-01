#!/bin/sh
# Starts a built server and gets its first page. Usage: scripts/smoke-server.sh DIRECTORY
set -eu
work=$(mktemp -d)
"$1/bloodshelf" --port 8699 --database "$work/smoke.db" "$work" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; rm -rf "$work"' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do
    curl -sf localhost:8699/ >"$work/page.html" && break
    sleep 1
done
grep -q 'data-bw-island="bloodshelf"' "$work/page.html"
echo "ok: the server sends its page"
