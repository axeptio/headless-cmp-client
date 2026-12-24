#!/usr/bin/env bash
set -euo pipefail

VERSION="${VERSION:-}"
if ! [[ "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::VERSION must look like v1.2.3"
  exit 1
fi

npm version "${VERSION#v}" --no-git-tag-version --allow-same-version --ignore-scripts
git add package.json package-lock.json
