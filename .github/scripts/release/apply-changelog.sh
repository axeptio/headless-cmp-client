#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "::error::$1"
  exit 1
}

heading="$(grep '^## \[' "$NOTES_FILE")" || fail "The notes have no version heading."
date="${heading#"## [${VERSION#v}] - "}"
[[ "$date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || fail "The notes are not one section for $VERSION."
[ "$(head -n 1 "$NOTES_FILE")" = "$heading" ] || fail "The notes do not start with the $VERSION heading."

if git rev-parse -q --verify "refs/tags/$VERSION" > /dev/null; then fail "$VERSION is already tagged."; fi

released="$(mktemp)"
if git cat-file -e "origin/$TARGET_BRANCH:CHANGELOG.md" 2>/dev/null; then
  git show "origin/$TARGET_BRANCH:CHANGELOG.md" > "$released"
else
  printf '# Changelog\n\nAll notable changes to this project will be documented in this file.\n\n' > "$released"
fi

last="$(sed -nE 's/^## \[v?([0-9]+\.[0-9]+\.[0-9]+)\].*/v\1/p' "$released" | sed -n 1p)"
if [ "$last" = "$VERSION" ] || [ "$(printf '%s\n' "$last" "$VERSION" | sort -V | tail -n 1)" != "$VERSION" ]; then
  fail "$VERSION is not newer than $last, the last release on $TARGET_BRANCH."
fi

rm -f CHANGELOG.md
line="$(grep -n '^## \[' "$released" | sed -n 1p | cut -d: -f1)" || true
if [ -n "$line" ]; then
  {
    head -n "$((line - 1))" "$released"
    cat "$NOTES_FILE"
    echo
    tail -n "+$line" "$released"
  } > CHANGELOG.md
else
  cat "$released" "$NOTES_FILE" > CHANGELOG.md
fi
