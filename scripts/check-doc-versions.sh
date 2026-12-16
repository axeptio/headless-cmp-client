#!/usr/bin/env bash
# Guard the guide against hard-coded "current version" statements.
#
# The guide is read from master and is not versioned, so a page must not say which
# version production runs today. Current versions live in docs/compatibility.md only.
#
# Fails when:
#   1. a page under docs/ says "Production runs" or "SDK release after";
#   2. a page under docs/ names 1.4.1 or 0.27.0, outside docs/compatibility.md and the
#      1.4.1 "Available from" rows of docs/api-reference/events.md;
#   3. a page under docs/, or README.md, names a legacy LTS version (2.5.2, 2.7.0, 3.1.1 or
#      2.4.0) outside docs/compatibility.md. WCAG success criterion numbers, such as
#      "WCAG 2.5.2", are not versions and are ignored;
#   4. docs/compatibility.md is missing, or a guide's version table does not link to it;
#   5. a row of the guide-ref table of docs/compatibility.md names a guide ref (tag vX.Y.Z or commit SHA) that
#      does not exist in this repository. Needs full history and tags (fetch-depth: 0).
#
# Usage: scripts/check-doc-versions.sh [repo root]   (default: the repo holding this script)
set -u

root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$root" || exit 2

failures=0
fail() {
  printf 'FAIL: %s\n' "$1"
  if [ -n "${2:-}" ]; then printf '%s\n' "$2" | sed 's/^/  /'; fi
  failures=$((failures + 1))
}

# 1. Statements that hard-code the current version.
hits=$(grep -rnE 'Production runs|SDK release after' docs || true)
if [ -n "$hits" ]; then
  fail 'a page hard-codes the current version ("Production runs" or "SDK release after"):' "$hits"
fi

# 2. Retired versions, outside the compatibility table and the events "Available from" rows.
hits=$(grep -rnE '1\.4\.1|0\.27\.0' docs \
  | grep -vE '^docs/compatibility\.md:' \
  | grep -vE '^docs/api-reference/events\.md:[0-9]+:\|.*\|[[:space:]]*1\.4\.1[[:space:]]*\|[[:space:]]*$' \
  || true)
if [ -n "$hits" ]; then
  fail 'a page names 1.4.1 or 0.27.0 outside docs/compatibility.md:' "$hits"
fi

# 3. Legacy LTS versions, outside the compatibility page. "WCAG x.y.z" is removed first.
legacy='2\.5\.2|2\.7\.0|3\.1\.1|2\.4\.0'
hits=$(grep -rnE "$legacy" docs README.md \
  | grep -vE '^docs/compatibility\.md:' \
  | sed -E 's/WCAG [0-9]+(\.[0-9]+)*//g' \
  | grep -E "$legacy" \
  || true)
if [ -n "$hits" ]; then
  fail 'a page names a legacy LTS version (2.5.2, 2.7.0, 3.1.1 or 2.4.0) outside docs/compatibility.md:' "$hits"
fi

# 4. The compatibility page exists and every guide links to it.
if [ ! -f docs/compatibility.md ]; then
  fail 'docs/compatibility.md is missing'
fi
for guide in native-ios native-android headless-native-app headless-other; do
  if ! grep -qF '](../compatibility.md' "docs/guides/$guide.md"; then
    fail "docs/guides/$guide.md does not link to ../compatibility.md"
  fi
done

# 5. Every guide ref in the compatibility table exists: a tag, or a commit.
# Read the first cell of every row of the first table (header and separator excluded), so a
# malformed value such as 117ad2g fails instead of being skipped. The tables after it, such
# as Legacy SDKs, hold no guide ref.
if [ -f docs/compatibility.md ]; then
  missing=""
  refs=$(awk '/^\|/ { seen = 1; print; next } seen { exit }' docs/compatibility.md \
    | grep -vE '^\|([[:space:]]*:?-+:?[[:space:]]*\|)+[[:space:]]*$' \
    | awk -F'|' '{ gsub(/[[:space:]`]/, "", $2); print ($2 == "" ? "<empty>" : $2) }' \
    | grep -vx 'Guideref')
  for ref in $refs; do
    if [[ "$ref" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
      git rev-parse --verify --quiet "refs/tags/$ref" >/dev/null || missing="$missing$ref (no such tag)"$'\n'
    elif [[ "$ref" =~ ^[0-9a-f]{7,40}$ ]]; then
      git cat-file -e "$ref^{commit}" 2>/dev/null || missing="$missing$ref (no such commit)"$'\n'
    else
      missing="$missing$ref (not a vX.Y.Z tag or a commit SHA)"$'\n'
    fi
  done
  if [ -n "$missing" ]; then
    fail 'docs/compatibility.md names a guide ref that does not exist:' "${missing%$'\n'}"
  fi
fi

if [ "$failures" -gt 0 ]; then
  printf '\n%d check(s) failed. Put current versions in docs/compatibility.md only.\n' "$failures"
  exit 1
fi
echo 'OK: no hard-coded current version; docs/compatibility.md is linked from every guide.'
