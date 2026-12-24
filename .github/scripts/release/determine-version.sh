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
  echo "::notice::No releasable commits since $version. Nothing to release."
  echo "skip=true" >> "$GITHUB_OUTPUT"
  exit 0
fi

echo "skip=false" >> "$GITHUB_OUTPUT"
echo "version=$version" >> "$GITHUB_OUTPUT"
