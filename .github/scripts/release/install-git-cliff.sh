#!/usr/bin/env bash
set -euo pipefail

name=git-cliff-2.13.1
sha256=9a1263f24e59a2f508c7b3d3283c9dea94a8bf697f96dbc18cc783cac6284546
archive="$RUNNER_TEMP/$name.tar.gz"

curl -fsSL "https://github.com/orhun/git-cliff/releases/download/v2.13.1/$name-x86_64-unknown-linux-gnu.tar.gz" -o "$archive"
echo "$sha256  $archive" | shasum -a 256 -c -
tar -xzf "$archive" -C "$RUNNER_TEMP"
echo "$RUNNER_TEMP/$name" >> "$GITHUB_PATH"
