#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "::error::$1"
  exit 1
}

names="$(cd "$ARTIFACT_DIR" && find . -mindepth 1 | LC_ALL=C sort)" || fail "The build artifact is missing."
[ "$names" = $'./notes.md\n./source-sha\n./version' ] || fail "The build artifact has missing or unexpected files."

for name in notes.md source-sha version; do
  file="$ARTIFACT_DIR/$name"
  if [ -L "$file" ] || [ ! -f "$file" ]; then fail "$name in the build artifact is not a regular file."; fi
  size="$(wc -c < "$file")"
  if [ "$size" -eq 0 ] || [ "$size" -gt 60000 ]; then fail "$name in the build artifact is empty or too large."; fi
  text="$(LC_ALL=C tr -d '\000-\010\013\014\016-\037\177' < "$file" | wc -c)"
  [ "$text" -eq "$size" ] || fail "$name in the build artifact has control characters."
done

version="$(cat "$ARTIFACT_DIR/version")"
[[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "The build artifact has no valid version."

if [ "$(cat "$ARTIFACT_DIR/source-sha")" != "$(git rev-parse HEAD)" ]; then
  fail "The build used another commit than this checkout. Run the workflow again."
fi

echo "version=$version" >> "$GITHUB_OUTPUT"
