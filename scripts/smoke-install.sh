#!/bin/sh
# Installs a package on this computer as an owner does, gets its page, and removes it. It needs Linux with
# systemd. Use it only on a computer that you can throw away. Usage: scripts/smoke-install.sh PACKAGE
set -eu
package=$(realpath "$1")
cd "$(dirname "$0")"
sudo env BLOODSHELF_PACKAGE="$package" sh install.sh
curl -sf localhost:8666/ | grep -q 'data-bw-island="bloodshelf"'
sudo sh /opt/bloodshelf/now/install.sh --remove
if curl -s localhost:8666/ >/dev/null; then echo "The server still runs." >&2; exit 1; fi
echo "ok: the package installs, sends its page, and goes away"
