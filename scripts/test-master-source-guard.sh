#!/usr/bin/env bash
set -u

root="$(cd "$(dirname "$0")/.." && pwd)"
guard="$(ruby -ryaml -e '
  puts YAML.load_file(ARGV[0])["jobs"]["master-source-guard"]["steps"][0]["run"]
' "$root/.github/workflows/master-source-guard.yml")"
[ -n "$guard" ] || { echo 'FAIL: no guard script found'; exit 1; }

repo=axeptio/headless-cmp-client
failures=0
n=0

expect() {
  local want="$1" head_repo="$2" head="$3" got=reject
  n=$((n + 1))
  if HEAD_REPO="$head_repo" HEAD="$head" bash -c "$guard" >/dev/null 2>&1; then got=accept; fi
  if [ "$got" = "$want" ]; then
    printf 'ok   %s %s:%s\n' "$want" "$head_repo" "$head"
  else
    printf 'FAIL want %s, got %s for %s:%s\n' "$want" "$got" "$head_repo" "$head"
    failures=$((failures + 1))
  fi
}

expect accept "$repo" develop
expect accept "$repo" hotfix/x
expect accept "$repo" release/2026-12-28
expect reject "$repo" hotfix/
expect reject "$repo" release/
expect reject "$repo" release/v0.3.0
expect reject "$repo" release/2026-12-28-x
expect reject "$repo" release/2026-1-1
expect reject "$repo" x/release/2026-12-28
expect reject "$repo" sync/master-to-develop-2026-12-28
expect reject "$repo" feature/x
expect reject someone/headless-cmp-client develop
expect reject someone/headless-cmp-client release/2026-12-28

printf '\n%d case(s), %d failed.\n' "$n" "$failures"
[ "$failures" -eq 0 ]
