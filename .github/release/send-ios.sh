#!/usr/bin/env bash
# send-ios.sh <dir> check|stable: lets Apple check the .ipa in <dir>. For "stable", it then sends the
# .ipa to TestFlight.
#
# Environment: BLOODSHELF_STORE_KEY (the .p8), BLOODSHELF_STORE_KEY_ID, BLOODSHELF_STORE_ISSUER.
. "$(dirname "$0")/lib.sh"

ipa=$(find "$1" -name 'Bloodshelf-*.ipa')
[ -f "$ipa" ] || die "There must be exactly one .ipa."
login=(--api-key "$BLOODSHELF_STORE_KEY_ID" --api-issuer "$BLOODSHELF_STORE_ISSUER" --p8-file-path "$BLOODSHELF_STORE_KEY")
# altool can report an error and still end with 0.
ask() {
  local out
  out=$(xcrun altool "$@" "${login[@]}" 2>&1) || { echo "$out"; die "altool $1 failed."; }
  echo "$out"
  ! grep -qE '^ *(\*\*\* )?(Error|ERROR)' <<< "$out" || die "altool $1 reported an error."
}
ask --validate-app "$ipa"
[ "$2" != stable ] || ask --upload-package "$ipa"
