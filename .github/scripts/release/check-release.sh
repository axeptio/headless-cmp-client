#!/usr/bin/env bash
set -euo pipefail

expected="$(mktemp -d "$RUNNER_TEMP/expected.XXXXXX")"
GITHUB_OUTPUT="$expected/output" NOTES_FILE="$expected/notes.md" bash "$(dirname "$0")/resolve-version.sh"

if [ "$(cat "$expected/output")" != "version=$VERSION" ] || ! cmp -s "$expected/notes.md" "$NOTES_FILE"; then
  echo "::error::The build artifact does not match CHANGELOG.md at this commit."
  exit 1
fi
