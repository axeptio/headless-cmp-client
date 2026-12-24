#!/usr/bin/env bash
set -u

config="${1:-$(cd "$(dirname "$0")/.." && pwd)/cliff.toml}"
command -v git-cliff >/dev/null || { echo 'FAIL: git-cliff is not on PATH'; exit 1; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
cd "$work" || exit 1
git init -q .
commit() { git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m "$1"; }
commit 'feat: first'
git tag v1.0.0
base="$(git rev-parse HEAD)"
failures=0

expect() {
  local want="$1" subject="$2" got
  git reset -q --hard "$base"
  commit "$subject"
  git-cliff --config "$config" --bump --unreleased --context --output "$work/context.json" 2>/dev/null
  got="$(jq -r '.[0].version // "none"' "$work/context.json")"
  if [ "$got" = "$want" ]; then
    printf 'ok   %s: %s\n' "$want" "$subject"
  else
    printf 'FAIL want %s, got %s: %s\n' "$want" "$got" "$subject"
    failures=$((failures + 1))
  fi
}

expect v1.0.0 'docs(compatibility): add the v1.0.0 row'
expect v1.0.0 'docs: add the v0.2.0 row to the compatibility table (MSK-548)'
expect v1.0.1 'docs(compatibility): describe x'
expect v1.0.1 'docs(compatibility): add the Legacy SDKs LTS table'
expect v1.0.1 'docs: add the row about tokens'
expect v1.0.1 'docs(faq): add the v1.0.0 row'

[ "$failures" -eq 0 ]
