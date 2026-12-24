#!/usr/bin/env bash
set -euo pipefail

git fetch origin "$SOURCE_BRANCH" "$TARGET_BRANCH"
if git merge-base --is-ancestor "origin/$TARGET_BRANCH" "origin/$SOURCE_BRANCH"; then
  echo "::notice::$SOURCE_BRANCH already contains $TARGET_BRANCH. No sync needed."
  exit 0
fi

sha="$(git rev-parse "origin/$TARGET_BRANCH")"
prefix="sync/$TARGET_BRANCH-to-$SOURCE_BRANCH-"
existing="$(gh pr list --base "$SOURCE_BRANCH" --state open --limit 500 \
  --json number,headRefName,isCrossRepository \
  --jq "[.[] | select(.isCrossRepository | not) | select(.headRefName | startswith(\"$prefix\"))][0] // empty | \"\(.number) \(.headRefName)\"")"

if [ -n "$existing" ]; then
  number="${existing%% *}"
  branch="${existing#* }"
  git fetch origin "$branch"
  if git merge-base --is-ancestor "$sha" "origin/$branch"; then
    echo "::notice::Sync-back PR #$number is up to date."
  elif git merge-base --is-ancestor "origin/$branch" "$sha"; then
    git push origin "$sha:refs/heads/$branch"
    echo "::notice::Sync-back PR #$number moved to $sha."
  else
    echo "::warning::Sync-back PR #$number has its own commits. Merge $TARGET_BRANCH into $branch by hand."
  fi
  exit 0
fi

branch="$prefix$(date -u +%Y-%m-%d)"
title="chore: sync $TARGET_BRANCH into $SOURCE_BRANCH after $VERSION"
git push --force-with-lease origin "$sha:refs/heads/$branch"

args=(--base "$SOURCE_BRANCH" --head "$branch" --title "$title"
  --body "Brings $TARGET_BRANCH back into $SOURCE_BRANCH. Merge with a merge commit: the next release fails while $SOURCE_BRANCH is behind.")
assignees="$(printf '%s' "${ASSIGNEES:-}" | tr -d '[:space:]')"
if [ -n "$assignees" ]; then args+=(--assignee "$assignees"); fi
url="$(gh pr create "${args[@]}")"
echo "::notice::Sync-back PR created: $url"
