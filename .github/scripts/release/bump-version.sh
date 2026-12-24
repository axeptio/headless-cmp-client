#!/usr/bin/env bash
set -euo pipefail

VERSION="${VERSION:-}"
if ! [[ "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::VERSION must look like v1.2.3"
  exit 1
fi

for file in package.json package-lock.json; do
  if [ -L "$file" ] || [ ! -f "$file" ]; then
    echo "::error::$file is not a regular file."
    exit 1
  fi
done

manifest="$(jq -e --indent 2 --arg version "${VERSION#v}" \
  'if (.version | type) == "string" then .version = $version else error("no version") end' package.json)"
lock="$(jq -e --indent 2 --arg version "${VERSION#v}" \
  'if (.version | type) == "string" and (.packages[""].version | type) == "string"
   then .version = $version | .packages[""].version = $version
   else error("no version") end' package-lock.json)"

printf '%s\n' "$manifest" > package.json
printf '%s\n' "$lock" > package-lock.json
git add package.json package-lock.json
