#!/usr/bin/env bash
# ios-credentials.sh <dir>: imports the Apple Distribution certificate into a new keychain in <dir>, and
# writes the App Store profile and the App Store Connect API key there. Prints nothing secret. Appends
# BLOODSHELF_KEYCHAIN, BLOODSHELF_IOS_IDENTITY, BLOODSHELF_IOS_PROFILE and BLOODSHELF_STORE_KEY to
# $GITHUB_ENV.
#
# Environment: APPLE_DISTRIBUTION_CERTIFICATE (base64 of the private key and the certificate, as PEM),
# APPLE_IOS_PROFILE (base64), APPLE_NOTARY_KEY (the .p8, as PEM or base64), BLOODSHELF_TEAM_ID.
. "$(dirname "$0")/lib.sh"

dir=$1
mkdir -p "$dir"
chmod 700 "$dir"
umask 077
keychain="$dir/distribution.keychain-db"
pem="$dir/distribution.pem"
key="$dir/store-key.p8"
profile="$dir/bloodshelf.mobileprovision"

printf '%s' "$APPLE_DISTRIBUTION_CERTIFICATE" | tr -d '\r\n ' | base64 -D > "$pem" ||
  die "APPLE_DISTRIBUTION_CERTIFICATE is not base64."
printf '%s' "$APPLE_IOS_PROFILE" | tr -d '\r\n ' | base64 -D > "$profile" || die "APPLE_IOS_PROFILE is not base64."

password=$(uuidgen)
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
openssl rsa -in "$pem" -out "$dir/key.pem" 2> /dev/null || die "APPLE_DISTRIBUTION_CERTIFICATE has no private key."
openssl x509 -in "$pem" -out "$dir/certificate.pem" || die "APPLE_DISTRIBUTION_CERTIFICATE has no certificate."
security import "$dir/key.pem" -k "$keychain" -t priv -f openssl -T /usr/bin/codesign > /dev/null
security import "$dir/certificate.pem" -k "$keychain" -t cert > /dev/null
rm -f "$pem" "$dir/key.pem" "$dir/certificate.pem"
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" > /dev/null
# codesign finds identities only in the search list.
# shellcheck disable=SC2046
security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
identity=$(security find-identity -p codesigning "$keychain" |
  sed -n "s/.*\"\(Apple Distribution:.*($BLOODSHELF_TEAM_ID)\)\".*/\1/p" | head -1)
[ -n "$identity" ] || die "There is no Apple Distribution identity for team $BLOODSHELF_TEAM_ID."
echo "Signing as $identity."

case "$APPLE_NOTARY_KEY" in
  -----BEGIN*) printf '%s\n' "$APPLE_NOTARY_KEY" > "$key" ;;
  *) printf '%s' "$APPLE_NOTARY_KEY" | tr -d '\r\n ' | base64 -D > "$key" || die "APPLE_NOTARY_KEY is neither PEM nor base64." ;;
esac

{
  echo "BLOODSHELF_KEYCHAIN=$keychain"
  echo "BLOODSHELF_IOS_IDENTITY=$identity"
  echo "BLOODSHELF_IOS_PROFILE=$profile"
  echo "BLOODSHELF_STORE_KEY=$key"
} >> "$GITHUB_ENV"
