#!/usr/bin/env bash
set -euo pipefail

: "${GNUPGHOME:?}"
trap 'rm -rf "$GNUPGHOME"' EXIT
if [ -d "$GNUPGHOME" ]; then gpgconf --kill gpg-agent; fi
