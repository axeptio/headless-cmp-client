#!/usr/bin/env bash
set -euo pipefail

: "${GNUPGHOME:?}"
if [ -d "$GNUPGHOME" ]; then
  gpgconf --kill gpg-agent
  rm -rf "$GNUPGHOME"
fi
