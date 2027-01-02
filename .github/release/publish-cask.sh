#!/usr/bin/env bash
# publish-cask.sh <dist>: puts the cask of this release in Casks/ on main. The repository is also its own Homebrew
# tap. It runs after publish-github-release.sh. A second run changes nothing.
#
# Environment: BLOODSHELF_VERSION, GITHUB_REPOSITORY, GITHUB_TOKEN credentials of the checkout.
. "$(dirname "$0")/lib.sh"

name="Bloodshelf-$BLOODSHELF_VERSION-macos-arm64.dmg"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bash "$(dirname "$0")/render-cask.sh" packaging/homebrew/bloodshelf.rb "$BLOODSHELF_VERSION" \
  "https://github.com/$GITHUB_REPOSITORY/releases/download/v$BLOODSHELF_VERSION/$name" "$1/$name" "$work/bloodshelf.rb"
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
# Somebody can push to main during the release.
for attempt in 1 2 3; do
  git fetch -q --depth 1 origin main
  git checkout -q --detach FETCH_HEAD
  mkdir -p Casks
  cp "$work/bloodshelf.rb" Casks/bloodshelf.rb
  git add --sparse Casks/bloodshelf.rb
  if git diff --cached --quiet; then echo "The cask is already there."; exit 0; fi
  git commit -q -m "Update the Homebrew cask to $BLOODSHELF_VERSION"
  git push -q origin HEAD:main && exit 0
  [ "$attempt" -lt 3 ] || die "The cask did not go to main after 3 attempts."
  sleep 5
done
