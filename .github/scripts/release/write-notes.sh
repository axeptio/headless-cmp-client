#!/usr/bin/env bash
set -euo pipefail

config="$(cd "$(dirname "$0")/../../.." && pwd)/cliff.toml"
notes="$(git-cliff --config "$config" --unreleased --tag "$VERSION" --strip header --output -)"
printf '%s\n' "$notes" | sed '/./,$!d' > "$NOTES_FILE"
