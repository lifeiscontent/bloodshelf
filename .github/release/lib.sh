# shellcheck shell=bash
# Shared helpers for the release scripts. Sourced, never executed.
#
# .github/release/ and .github/workflows/release.yml are the security
# boundary for releases. Jobs that hold a secret or an OIDC token check out
# only this directory and run only these scripts, on verified artifacts that
# they treat as data: they never build, install dependencies, or execute
# repository code or artifact contents. Every value that names a destination
# comes from the environment the workflow sets.

# These scripts are adapted from Switchblade (LICENSE.switchblade).

set -euo pipefail

die() {
  echo "::error::$*" >&2
  exit 1
}

sha256() {
  if command -v sha256sum > /dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi
}

# import_identity <pem> <keychain>: imports the private key and the certificate of a PEM file. Apple's
# importer refuses a .p12 with no password, and it refuses the key format of OpenSSL 3. Thus this uses
# the openssl of the system, and not the one of Homebrew.
import_identity() {
  local work
  work=$(mktemp -d)
  (
    umask 077
    /usr/bin/openssl rsa -in "$1" -out "$work/key.pem" 2> /dev/null || die "There is no private key."
    /usr/bin/openssl x509 -in "$1" -out "$work/certificate.pem" 2> /dev/null || die "There is no certificate."
    security import "$work/key.pem" -k "$2" -t priv -f openssl -T /usr/bin/codesign -T /usr/bin/security > /dev/null
    security import "$work/certificate.pem" -k "$2" -t cert > /dev/null
  ) || { rm -rf "$work"; die "The certificate did not import."; }
  rm -rf "$work"
}
