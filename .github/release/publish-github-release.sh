#!/usr/bin/env bash
# publish-github-release.sh <dist>: puts every file in <dist> on the GitHub release of
# BLOODSHELF_RELEASE_TAG, with the notes from changelog/<version>.md, and checks each file there. It runs
# after tag-release.sh. A second run adds only what is missing.
#
# Environment: BLOODSHELF_VERSION, BLOODSHELF_RELEASE_TAG, SHA, GITHUB_REPOSITORY, GH_TOKEN.
. "$(dirname "$0")/lib.sh"

dist=$1
tag=$BLOODSHELF_RELEASE_TAG
repo=$GITHUB_REPOSITORY
[ "$tag" = "v$BLOODSHELF_VERSION" ] || die "The release tag is $tag, not v$BLOODSHELF_VERSION."
[ "$(gh api "repos/$repo/git/ref/tags/$tag" --jq .object.sha)" = "$SHA" ] || die "Tag $tag does not name $SHA."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for name in macos-arm64.dmg macos-arm64.zip linux-{x64,arm64}.tar.gz{,.sha256}; do
  ls "$dist"/*-"$BLOODSHELF_VERSION-$name" > /dev/null || die "The release has no $name."
done
bash "$(dirname "$0")/release-notes.sh" "$BLOODSHELF_VERSION" > "$work/notes.md"
gh release view "$tag" -R "$repo" > /dev/null 2>&1 ||
  gh release create "$tag" -R "$repo" --verify-tag --title "$tag" --notes-file "$work/notes.md" --latest=true
gh release view "$tag" -R "$repo" --json assets > "$work/release.json"
for file in "$dist"/*; do
  name=$(basename "$file")
  jq -e --arg name "$name" '.assets | any(.name == $name)' "$work/release.json" > /dev/null ||
    gh release upload "$tag" "$file" -R "$repo"
  gh release download "$tag" -R "$repo" --pattern "$name" --dir "$work/mirror" --clobber
  cmp -s "$file" "$work/mirror/$name" || die "GitHub's $name differs from the release bytes."
done
echo "https://github.com/$repo/releases/tag/$tag" >> "$GITHUB_STEP_SUMMARY"
