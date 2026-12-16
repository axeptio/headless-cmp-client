#!/usr/bin/env bash
# Tests for scripts/check-doc-versions.sh.
#
# Each case copies the repository to a temporary directory, changes one file, and runs the
# check on the copy. The copy keeps the git metadata, so the guide-ref check still resolves
# tags and commits (CI checks out with fetch-depth: 0).
#
# Usage: scripts/test-check-doc-versions.sh
set -u

root="$(cd "$(dirname "$0")/.." && pwd)"
check="$root/scripts/check-doc-versions.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

failures=0
n=0

copy_repo() {
  local dest="$work/case$n"
  mkdir -p "$dest"
  (cd "$root" && tar --exclude='./examples/react-native/node_modules' -cf - .) | (cd "$dest" && tar -xf -)
  printf '%s' "$dest"
}

# expect <pass|fail> <name> <command run in the copy> [text the failure output must contain]
expect() {
  local want="$1" name="$2" cmd="$3" reason="${4:-}" dir out status
  n=$((n + 1))
  dir="$(copy_repo)"
  if ! (cd "$dir" && eval "$cmd"); then
    printf 'FAIL %s (setup command failed)\n' "$name"
    failures=$((failures + 1))
    return
  fi
  out="$(bash "$check" "$dir" 2>&1)"
  status=$?
  if [ -n "$reason" ] && ! printf '%s' "$out" | grep -qF "$reason"; then
    printf 'FAIL %s (output does not say: %s)\n' "$name" "$reason"
    printf '%s\n' "$out" | sed 's/^/     /'
    failures=$((failures + 1))
  elif { [ "$want" = pass ] && [ "$status" -eq 0 ]; } || { [ "$want" = fail ] && [ "$status" -ne 0 ]; }; then
    printf 'ok   %s\n' "$name"
  else
    printf 'FAIL %s (want %s, exit %d)\n' "$name" "$want" "$status"
    printf '%s\n' "$out" | sed 's/^/     /'
    failures=$((failures + 1))
  fi
}

expect pass 'the guide as it is' ':'

# Legacy LTS versions are named in docs/compatibility.md only.
for v in 2.5.2 2.7.0 3.1.1 2.4.0; do
  expect fail "legacy version $v in docs/faq.md" "printf '\nInstall $v.\n' >> docs/faq.md" 'names a legacy LTS version'
  expect fail "legacy version $v in a guide" "printf '\nInstall $v.\n' >> docs/guides/legacy-sdks.md" 'names a legacy LTS version'
  expect fail "legacy version $v in README.md" "printf '\nInstall $v.\n' >> README.md" 'names a legacy LTS version'
done
expect pass 'a WCAG success criterion number is not a version' \
  "printf '\nSee WCAG 2.5.2 and WCAG 2.4.0.\n' >> docs/ui/accessibility.md"

# The compatibility page holds the legacy table, and its rows are not guide refs.
expect pass 'the Legacy SDKs table lists the LTS versions' \
  "grep -q '^## Legacy SDKs' docs/compatibility.md && grep -qE '^\\| Flutter SDK .*\\| 3\\.1\\.1 ' docs/compatibility.md"
expect fail 'a guide ref that does not exist still fails' \
  "sed 's/^| \`v0.2.0\`  |/| \`v9.9.9\`  |/' docs/compatibility.md > compat.tmp && mv compat.tmp docs/compatibility.md && grep -q 'v9.9.9' docs/compatibility.md" \
  'v9.9.9 (no such tag)'

# Retired versions (existing rule).
expect fail 'retired version 0.27.0 in a guide' "printf '\nRuns 0.27.0.\n' >> docs/faq.md" 'names 1.4.1 or 0.27.0'

printf '\n%d case(s), %d failed.\n' "$n" "$failures"
[ "$failures" -eq 0 ]
