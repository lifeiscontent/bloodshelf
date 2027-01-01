#!/usr/bin/env bash
# plan.sh: decides what this run builds and writes the plan to $GITHUB_OUTPUT.
#
#   check  builds, signs and verifies, and publishes nothing. Its last job pushes and deletes a
#          throwaway tag.
#   stable releases the latest vX.Y.Z tag raised by BUMP (patch, minor or major), or the version in
#          VERSION for the first release. Needs changelog/<version>.md. Tags never start a release:
#          tag-release.sh makes the tag last.
#
# Environment: CHANNEL, BUMP, REF_NAME, GITHUB_RUN_NUMBER, GITHUB_REPOSITORY, GH_TOKEN.
. "$(dirname "$0")/lib.sh"

[ "$REF_NAME" = main ] || die "Releases run from main, not $REF_NAME."
semver='^[0-9]+\.[0-9]+\.[0-9]+$'
base=$(tr -d '[:space:]' < VERSION)
[[ "$base" =~ $semver ]] || die "VERSION must look like 1.2.3, not '$base'."
latest=$(gh api "repos/$GITHUB_REPOSITORY/git/matching-refs/tags/v" --paginate --jq '.[].ref' |
  sed -n 's|^refs/tags/v||p' | grep -E "$semver" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1 || true)

version=$base
if [ -n "$latest" ]; then
  IFS=. read -r major minor patch <<< "$latest"
  case "$BUMP" in
    patch) version="$major.$minor.$((patch + 1))" ;;
    minor) version="$major.$((minor + 1)).0" ;;
    major) version="$((major + 1)).0.0" ;;
    *) die "Unknown bump $BUMP." ;;
  esac
fi
case "$CHANNEL" in
  check) tag="v0.0.0-test-$GITHUB_RUN_NUMBER" ;;
  stable)
    tag="v$version"
    [ -n "$(bash "$(dirname "$0")/release-notes.sh" "$version" | tr -d '[:space:]')" ] ||
      die "Add release notes at changelog/$version.md first."
    ;;
  *) die "Unknown channel $CHANNEL." ;;
esac
{
  echo "version=$version"
  echo "tag=$tag"
  echo "build-number=$GITHUB_RUN_NUMBER"
} >> "$GITHUB_OUTPUT"
echo "Bloodshelf $version ($CHANNEL), latest tag: ${latest:-none}." >> "$GITHUB_STEP_SUMMARY"
