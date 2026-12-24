#!/usr/bin/env bash
set -u

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

check() {
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s: want "%s", got "%s"\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}

new_repo() {
  rm -rf "$work/repo" && mkdir "$work/repo" && cd "$work/repo" || exit 1
  git init -q .
  cp "$root/package.json" "$root/package-lock.json" .
  node -e '
    const fs = require("fs");
    const p = JSON.parse(fs.readFileSync("package.json"));
    p.scripts.preversion = "touch lifecycle-ran";
    p.scripts.version = "touch lifecycle-ran";
    fs.writeFileSync("package.json", JSON.stringify(p, null, 2) + "\n");
  '
  git add .
  git -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm init
}

versions() {
  node -p '
    const l = require("./package-lock.json");
    [require("./package.json").version, l.version, l.packages[""].version].join(" ")
  '
}

new_repo
VERSION=v9.8.7 bash "$here/bump-version.sh" >/dev/null 2>&1
check 'exit code' 0 $?
check 'package.json and both lock fields' '9.8.7 9.8.7 9.8.7' "$(versions)"
check 'staged files' 'package-lock.json package.json' "$(git diff --cached --name-only | sort | xargs)"
check 'three changed lines' 3 "$(git diff --cached --numstat | awk '{ s += $1 } END { print s }')"
check 'no lifecycle script ran' no "$([ -e lifecycle-ran ] && echo yes || echo no)"
check 'no commit or tag' '1 ' "$(git rev-list --count HEAD) $(git tag)"
VERSION=v9.8.7 bash "$here/bump-version.sh" >/dev/null 2>&1
check 'same version again' 0 $?

for bad in '' 9.8.7 v9.8 'v9.8.7;id' v9.8.7-rc.1; do
  new_repo
  before="$(versions)"
  VERSION="$bad" bash "$here/bump-version.sh" >/dev/null 2>&1
  check "rejects \"$bad\"" 1 $?
  check "leaves files alone for \"$bad\"" "$before" "$(versions)"
done

[ "$failures" -eq 0 ]
