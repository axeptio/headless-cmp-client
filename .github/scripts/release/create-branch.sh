#!/usr/bin/env bash
set -euo pipefail

branch="release/$(date -u +%Y-%m-%d)"

rc=0
git ls-remote --exit-code --heads origin "refs/heads/$branch" > /dev/null || rc=$?
case "$rc" in
  0) git fetch origin "$branch" ;;
  2) ;;
  *)
    echo "::error::Cannot read origin to look for $branch (git ls-remote exit code $rc)."
    exit 1
    ;;
esac

git checkout -B "$branch" --no-track HEAD
echo "branch_name=$branch" >> "$GITHUB_OUTPUT"
