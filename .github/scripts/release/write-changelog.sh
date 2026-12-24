#!/usr/bin/env bash
set -euo pipefail

config="$(cd "$(dirname "$0")/../../.." && pwd)/cliff.toml"
git-cliff --config "$config" --unreleased --tag "$VERSION" --strip header --output "$NOTES_FILE"
git-cliff --config "$config" --unreleased --tag "$VERSION" --prepend CHANGELOG.md --output -
