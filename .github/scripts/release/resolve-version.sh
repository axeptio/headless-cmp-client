#!/usr/bin/env bash
set -euo pipefail

if [ ! -f CHANGELOG.md ]; then
  echo "::error::CHANGELOG.md not found."
  exit 1
fi

version="$(sed -nE 's/^## \[v?([0-9]+\.[0-9]+\.[0-9]+)\].*/v\1/p' CHANGELOG.md | sed -n 1p)"
if [ -z "$version" ]; then
  echo "::error::No version heading in CHANGELOG.md."
  exit 1
fi

awk 'found && /^## \[v?[0-9]/{exit} /^## \[v?[0-9]/{found=1; next} found{print}' CHANGELOG.md > "$NOTES_FILE"
echo "version=$version" >> "$GITHUB_OUTPUT"
