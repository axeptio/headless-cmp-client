#!/usr/bin/env bash
set -euo pipefail

if gh release view "$VERSION" > /dev/null 2>&1; then
  echo "::notice::GitHub Release $VERSION already exists."
  exit 0
fi

gh release create "$VERSION" --verify-tag --title "$VERSION" --notes-file "$NOTES_FILE" --latest
