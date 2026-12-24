#!/usr/bin/env bash
set -euo pipefail

accepted=.github/release-accepted-tags
ref="refs/tags/$VERSION"
remote="$(git ls-remote origin "$ref")"

if [ -n "$remote" ]; then
  git fetch --quiet --no-tags --force origin "$ref:$ref"
  tagged="$(git rev-parse --verify "$ref^{commit}")"
  if [ -f "$accepted" ] && grep -qxF -- "$VERSION $tagged" "$accepted"; then
    echo "::notice::Tag $VERSION already exists on $tagged, as listed in $accepted."
    exit 0
  fi
fi

sha="$(git log --first-parent --diff-merges=first-parent --no-patch -S"## [${VERSION#v}]" --format=%H -- CHANGELOG.md | tail -n 1)"
if [ -z "$sha" ]; then
  echo "::error::No commit introduces the ${VERSION#v} section of CHANGELOG.md."
  exit 1
fi

if [ -n "$remote" ]; then
  if [ "$tagged" != "$sha" ]; then
    echo "::error::Tag $VERSION exists on $tagged, but the release commit is $sha."
    exit 1
  fi
  if ! git verify-tag "$ref"; then
    echo "::error::Tag $VERSION exists, but it is not signed with the release key."
    exit 1
  fi
  echo "::notice::Tag $VERSION already exists on $sha with a valid signature."
  exit 0
fi

git tag -f -s "$VERSION" -m "Release $VERSION" "$sha"
git push origin "$ref"
echo "::notice::Tag $VERSION created on $sha."
