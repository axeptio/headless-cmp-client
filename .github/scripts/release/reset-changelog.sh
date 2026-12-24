#!/usr/bin/env bash
set -euo pipefail

if git cat-file -e "origin/$TARGET_BRANCH:CHANGELOG.md" 2>/dev/null; then
  git checkout "origin/$TARGET_BRANCH" -- CHANGELOG.md
else
  : > CHANGELOG.md
fi
