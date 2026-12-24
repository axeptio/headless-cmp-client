#!/usr/bin/env bash
set -euo pipefail

mkdir "$ARTIFACT_DIR"
printf '%s\n' "$VERSION" > "$ARTIFACT_DIR/version"
git rev-parse HEAD > "$ARTIFACT_DIR/source-sha"
cp "$NOTES_FILE" "$ARTIFACT_DIR/notes.md"
