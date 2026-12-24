#!/usr/bin/env bash
set -euo pipefail

version="$(printf '%s' "${RAW_VERSION:-}" | tr -d '[:space:]')"

if [ -z "$version" ] || [ "$version" = null ]; then
  echo "::notice::No releasable commits. Nothing to release."
  echo "skip=true" >> "$GITHUB_OUTPUT"
  exit 0
fi

if ! [[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::Unexpected version from git-cliff: $version"
  exit 1
fi

if git rev-parse -q --verify "refs/tags/$version" > /dev/null; then
  if git cat-file -e "origin/$TARGET_BRANCH:CHANGELOG.md" 2>/dev/null; then
    last="$(git show "origin/$TARGET_BRANCH:CHANGELOG.md" | sed -nE 's/^## \[v?([0-9]+\.[0-9]+\.[0-9]+)\].*/v\1/p' | sed -n 1p)"
    if [ "$version" != "$last" ]; then
      echo "::error::Tag $version exists, but the last release on $TARGET_BRANCH is ${last:-unknown}. Check who created the tag."
      exit 1
    fi
  fi
  echo "::notice::No releasable commits since $version. Nothing to release."
  echo "skip=true" >> "$GITHUB_OUTPUT"
  exit 0
fi

echo "skip=false" >> "$GITHUB_OUTPUT"
echo "version=$version" >> "$GITHUB_OUTPUT"
