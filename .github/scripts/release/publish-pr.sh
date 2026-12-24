#!/usr/bin/env bash
set -euo pipefail

git add CHANGELOG.md
git diff --cached --quiet || git commit -S -m "chore: update changelog for $VERSION"
git push --force-with-lease origin "HEAD:refs/heads/$BRANCH_NAME"

title="chore(release): $VERSION"
body="$(printf 'Release %s\n\nMerge with a merge commit.\n\n%s' "$VERSION" "$(cat "$NOTES_FILE")")"

older="$(gh pr list --base "$TARGET_BRANCH" --state open --limit 500 \
  --json number,headRefName,isCrossRepository \
  --jq '.[] | select(.isCrossRepository | not) | select(.headRefName | test("^release/[0-9]{4}-[0-9]{2}-[0-9]{2}$")) | "#\(.number) (\(.headRefName))"' \
  | grep -vF "($BRANCH_NAME)" | paste -sd ' ' -)" || true
if [ -n "$older" ]; then
  echo "::warning::Older release PR still open: $older. Close it or merge it before this one."
fi

existing="$(gh pr list --base "$TARGET_BRANCH" --head "$BRANCH_NAME" --state open \
  --json number,isCrossRepository \
  --jq '[.[] | select(.isCrossRepository | not)][0].number // empty')"
if [ -n "$existing" ]; then
  gh pr edit "$existing" --title "$title" --body "$body"
  echo "::notice::Release PR #$existing updated for $VERSION."
  exit 0
fi

args=(--base "$TARGET_BRANCH" --head "$BRANCH_NAME" --title "$title" --body "$body")
assignees="$(printf '%s' "${ASSIGNEES:-}" | tr -d '[:space:]')"
reviewers="$(printf '%s' "${REVIEWERS:-}" | tr -d '[:space:]')"
if [ -n "$assignees" ]; then args+=(--assignee "$assignees"); fi
if [ -n "$reviewers" ]; then args+=(--reviewer "$reviewers"); fi
url="$(gh pr create "${args[@]}")"
echo "::notice::Release PR created for $VERSION: $url"
