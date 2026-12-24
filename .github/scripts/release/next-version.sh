#!/usr/bin/env bash
set -euo pipefail

config="$(cd "$(dirname "$0")/../../.." && pwd)/cliff.toml"
version="$(git-cliff --config "$config" --bump --unreleased --context --output - | jq -r '.[0].version // empty')"
echo "version=$version" >> "$GITHUB_OUTPUT"
