#!/usr/bin/env bash
# render-cask.sh <template> <version> <url> <disk image> <out>: writes the Homebrew cask for a disk image.
. "$(dirname "$0")/lib.sh"

[ "$#" = 5 ] || die "render-cask.sh needs a template, a version, a URL, a disk image and the file to write."
[[ "$2" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "The version must look like 1.2.3, not '$2'."
sum=$(sha256 "$4" | cut -d' ' -f1)
# The cask makes its URL from the version, thus `brew livecheck` can use it.
url=${3//$2/'#{version}'}
mkdir -p "$(dirname "$5")"
sed -e "s|@VERSION@|$2|" -e "s|@SHA256@|$sum|" -e "s|@URL@|$url|" "$1" > "$5"
! grep -q '@[A-Z0-9]*@' "$5" || die "The cask still has an empty place."
