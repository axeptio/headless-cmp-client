#!/usr/bin/env bash
set -euo pipefail

if [ -n "$(git ls-remote origin "refs/tags/$VERSION")" ]; then
  echo "::notice::Tag $VERSION already exists."
  exit 0
fi

sha="$(git log --first-parent --diff-merges=first-parent --no-patch -S"## [${VERSION#v}]" --format=%H -- CHANGELOG.md | tail -n 1)"
if [ -z "$sha" ]; then
  echo "::error::No commit introduces the ${VERSION#v} section of CHANGELOG.md."
  exit 1
fi

git tag -f -s "$VERSION" -m "Release $VERSION" "$sha"
git push origin "refs/tags/$VERSION"
echo "::notice::Tag $VERSION created on $sha."
