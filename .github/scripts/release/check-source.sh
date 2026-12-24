#!/usr/bin/env bash
set -euo pipefail

git fetch origin "$TARGET_BRANCH"
read -r behind ahead < <(git rev-list --left-right --count "origin/$TARGET_BRANCH...HEAD")
echo "$SOURCE_BRANCH is $ahead commit(s) ahead of and $behind commit(s) behind $TARGET_BRANCH"

if [ "$behind" -gt 0 ]; then
  echo "::error::$SOURCE_BRANCH is $behind commit(s) behind $TARGET_BRANCH. Back-merge $TARGET_BRANCH into $SOURCE_BRANCH before cutting a release."
  exit 1
fi

if git cat-file -e "origin/$TARGET_BRANCH:CHANGELOG.md" 2>/dev/null; then
  last="$(git show "origin/$TARGET_BRANCH:CHANGELOG.md" | sed -nE 's/^## \[v?([0-9]+\.[0-9]+\.[0-9]+)\].*/v\1/p' | sed -n 1p)"
  if [ -n "$last" ] && ! git rev-parse -q --verify "refs/tags/$last" > /dev/null; then
    echo "::error::$last is released on $TARGET_BRANCH but not tagged. Run the auto-release workflow first."
    exit 1
  fi
  if [ -n "$last" ]; then
    if ! git merge-base --is-ancestor "refs/tags/$last" "origin/$TARGET_BRANCH"; then
      echo "::error::Tag $last is not on $TARGET_BRANCH. Check who moved it."
      exit 1
    fi
    other="$(git tag --list 'v[0-9]*' --no-merged "refs/tags/$last")"
    same="$(git tag --list 'v[0-9]*' --points-at "refs/tags/$last^{commit}")"
    stray="$(printf '%s\n' "$other" "$same" | awk -v last="$last" 'NF && $0 != last' | paste -sd ' ' -)"
    if [ -n "$stray" ]; then
      echo "::error::Unexpected version tag: $stray. It is not part of $last, the last release, and would change the next one. Check who created it."
      exit 1
    fi
  fi
fi

if [ "$ahead" -eq 0 ]; then
  echo "::notice::$SOURCE_BRANCH has no new commits. Nothing to release."
  echo "has_changes=false" >> "$GITHUB_OUTPUT"
else
  echo "has_changes=true" >> "$GITHUB_OUTPUT"
fi
