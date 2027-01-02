#!/bin/sh
# Installs the Bloodshelf server on Linux, starts it with the computer, and updates it each night.
#
# On a computer that has its own name on the internet:
#     curl -fsSL https://raw.githubusercontent.com/seriouslyseriousllc/bloodshelf/main/scripts/install.sh | sudo sh -s -- --name media.example.com
# At home, without HTTPS: the same command without `--name ...`.
#
# --name NAME    The name of this computer. The script gets a certificate for it from Let's Encrypt.
# --media DIR    The directory with the media. The default is /srv/media.
# --update       Installs the latest version with the settings of the last time.
# --remove       Removes the server. The media and the catalogue stay.
#
# A second run changes the settings that you give, and keeps the others.
set -eu

repo=https://github.com/seriouslyseriousllc/bloodshelf
top=/opt/bloodshelf
data=/var/lib/bloodshelf
settings=/etc/bloodshelf/settings
units=/etc/systemd/system

say() { echo "$*"; }
die() { echo "error: $*" >&2; exit 1; }

main() {
    [ "$(uname -s)" = Linux ] || die "This script is for Linux. On a Mac, use the app."
    [ "$(id -u)" = 0 ] || die "Run this script as root, for example with sudo."
    [ -d /run/systemd/system ] || die "This computer does not use systemd."
    case "$(uname -m)" in
        x86_64) cpu=x64 ;;
        aarch64) cpu=arm64 ;;
        *) die "There is no Bloodshelf for the processor $(uname -m)." ;;
    esac

    name=
    media=/srv/media
    # shellcheck source=/dev/null
    [ ! -f "$settings" ] || . "$settings"
    update=
    while [ $# -gt 0 ]; do
        case "$1" in
            --name) [ $# -gt 1 ] || die "Give a name after --name."; name=$2; shift ;;
            --media) [ $# -gt 1 ] || die "Give a directory after --media."; media=$2; shift ;;
            --update) update=1 ;;
            --remove) remove; return ;;
            *) die "This script does not know $1." ;;
        esac
        shift
    done
    # The two values go to files that a shell and systemd read.
    case "$name" in *[!A-Za-z0-9.-]*) die "$name is not the name of a computer." ;; esac
    case "$media" in /*) ;; *) die "Give the complete path of the directory with the media." ;; esac
    case "$media" in *[!A-Za-z0-9._/-]*) die "Use a directory whose path has only letters, digits and . _ - /" ;; esac

    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    get_version
    old=$(readlink "$top/now" 2>/dev/null || true)
    if [ -n "$update" ] && [ "$old" = "$version" ]; then say "Bloodshelf $version is the latest version."; return; fi

    id bloodshelf >/dev/null 2>&1 || useradd --system --home-dir "$data" --shell /usr/sbin/nologin bloodshelf
    install -d -o bloodshelf -g bloodshelf -m 750 "$data"
    [ -d "$media" ] || install -d -o bloodshelf -g bloodshelf -m 755 "$media"
    runuser -u bloodshelf -- test -r "$media" || die "The user bloodshelf cannot read $media."
    runuser -u bloodshelf -- test -w "$media" || say "note: The user bloodshelf cannot write to $media, thus the apps cannot add media."
    install -d -m 755 "$(dirname "$settings")"
    printf 'name=%s\nmedia=%s\n' "$name" "$media" >"$settings"

    rm -rf "${top:?}/$version"
    install -d -m 755 "$top/$version"
    tar -xzf "$work/bloodshelf.tar.gz" -C "$top/$version" --strip-components=1 --no-same-owner
    # certbot renews the certificate itself, thus an update does not need it.
    if [ -n "$name" ] && [ -z "$update" ]; then get_certificate; fi
    write_units
    ln -sfn "$version" "$top/now"
    systemctl daemon-reload
    systemctl enable --quiet bloodshelf.service bloodshelf-update.timer
    systemctl restart bloodshelf-update.timer
    systemctl restart bloodshelf.service
    if ! is_up; then
        journalctl -u bloodshelf.service -n 15 --no-pager -o cat >&2
        if [ -z "$old" ] || [ "$old" = "$version" ]; then die "The server does not start."; fi
        ln -sfn "$old" "$top/now"
        systemctl restart bloodshelf.service
        die "Bloodshelf $version does not start, thus $old runs again."
    fi
    # Only the version before this one stays.
    for dir in "$top"/*/; do
        kept=$(basename "$dir")
        if [ "$kept" != now ] && [ "$kept" != "$version" ] && [ "$kept" != "$old" ]; then rm -rf "$dir"; fi
    done
    say "Bloodshelf $version runs. Its media is in $media."
    # The server wrote this line at its last start.
    journalctl -u bloodshelf.service -o cat --no-pager -n 20 | grep -E '^(Open|To make your account)' | tail -1
}

# Finds the latest version and gets its package. BLOODSHELF_PACKAGE can name a package on this computer.
get_version() {
    if [ -n "${BLOODSHELF_PACKAGE:-}" ]; then
        cp "$BLOODSHELF_PACKAGE" "$work/bloodshelf.tar.gz"
    else
        latest=$(curl -fsSI -o /dev/null -w '%{redirect_url}' "$repo/releases/latest")
        case "$latest" in */tag/v*) ;; *) die "Bloodshelf has no release yet." ;; esac
        file="bloodshelf-${latest##*/tag/v}-linux-$cpu.tar.gz"
        curl -fsSL -o "$work/bloodshelf.tar.gz" "$repo/releases/download/${latest##*/tag/}/$file"
        curl -fsSL -o "$work/sum" "$repo/releases/download/${latest##*/tag/}/$file.sha256"
        [ "$(cut -d ' ' -f 1 "$work/sum")" = "$(sha256sum "$work/bloodshelf.tar.gz" | cut -d ' ' -f 1)" ] || die "The package is not complete. Try again."
    fi
    version=$(tar -tzf "$work/bloodshelf.tar.gz" | head -1 | sed -E 's/^bloodshelf-(.+)-linux-.*$/\1/')
    case "$version" in '' | *[!A-Za-z0-9.-]*) die "This is not a package of Bloodshelf." ;; esac
}

# certbot gets the certificate, and its own timer renews it. Bloodshelf cannot read the files of certbot,
# thus the hook copies them. Bloodshelf sees the new files itself.
get_certificate() {
    if ! command -v certbot >/dev/null; then
        if command -v apt-get >/dev/null; then
            apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get install -yq certbot
        elif command -v dnf >/dev/null; then dnf install -yq certbot
        else die "Install certbot, then run this script again."; fi
    fi
    if command -v ufw >/dev/null && ufw status | grep -q '^Status: active'; then ufw allow 80/tcp >/dev/null; ufw allow 443/tcp >/dev/null; fi
    hook=/etc/letsencrypt/renewal-hooks/deploy/bloodshelf
    install -d "$(dirname "$hook")"
    cat >"$hook" <<HOOK
#!/bin/sh
set -eu
install -d -o bloodshelf -g bloodshelf -m 700 $data/tls
install -o bloodshelf -g bloodshelf -m 600 /etc/letsencrypt/live/$name/privkey.pem $data/tls/key.pem
install -o bloodshelf -g bloodshelf -m 600 /etc/letsencrypt/live/$name/fullchain.pem $data/tls/chain.pem
HOOK
    chmod 755 "$hook"
    # BLOODSHELF_ACME is the address of a different certificate authority, for tests.
    certbot certonly --standalone --non-interactive --agree-tos --register-unsafely-without-email --keep-until-expiring \
        ${BLOODSHELF_ACME:+--server "$BLOODSHELF_ACME" --no-verify-ssl} -d "$name" ||
        die "There is no certificate for $name. Make sure that the name has the address of this computer, and that port 80 is open."
    "$hook"
}

write_units() {
    if [ -n "$name" ]; then
        port=443
        options="--address https://$name --certificate $data/tls/chain.pem --key $data/tls/key.pem"
    else port=8666; options=; fi
    cat >"$units/bloodshelf.service" <<UNIT
[Unit]
Description=Bloodshelf media server
After=network-online.target
Wants=network-online.target

[Service]
User=bloodshelf
ExecStart=$top/now/bloodshelf --lan --port $port --database $data/library.db $options $media
# This file can have TMDB_TOKEN=...
EnvironmentFile=-/etc/bloodshelf/environment
Restart=on-failure
RestartSec=5
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=yes
ProtectSystem=strict
ReadWritePaths=$data $media
ProtectHome=read-only
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictSUIDSGID=yes
LockPersonality=yes

[Install]
WantedBy=multi-user.target
UNIT
    cat >"$units/bloodshelf-update.service" <<UNIT
[Unit]
Description=Update of the Bloodshelf media server
After=network-online.target

[Service]
Type=oneshot
ExecStart=/bin/sh $top/now/install.sh --update
UNIT
    cat >"$units/bloodshelf-update.timer" <<UNIT
[Unit]
Description=Nightly update of the Bloodshelf media server

[Timer]
OnCalendar=*-*-* 04:00
RandomizedDelaySec=1h
Persistent=yes

[Install]
WantedBy=timers.target
UNIT
}

# The first look at a large library takes time. Thus the server only must stay alive after one minute.
is_up() {
    for _ in $(seq 60); do
        if [ -n "$name" ]; then curl -fsSk -o /dev/null --resolve "$name:443:127.0.0.1" "https://$name/" 2>/dev/null && return 0
        else curl -fsS -o /dev/null http://localhost:8666/ 2>/dev/null && return 0; fi
        [ "$(systemctl show -p NRestarts --value bloodshelf.service)" = 0 ] || return 1
        sleep 1
    done
    systemctl is-active --quiet bloodshelf.service
}

remove() {
    systemctl disable --now --quiet bloodshelf.service bloodshelf-update.timer 2>/dev/null || true
    rm -f "$units/bloodshelf.service" "$units/bloodshelf-update.service" "$units/bloodshelf-update.timer" /etc/letsencrypt/renewal-hooks/deploy/bloodshelf
    rm -rf "$top"
    systemctl daemon-reload
    say "Bloodshelf is removed. The catalogue is in $data, and the media is in $media."
}

# The shell reads the complete script before it starts, also when it comes through a pipe.
main "$@"
