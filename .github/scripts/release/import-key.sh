#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "::error::$1"
  exit 1
}

key="${GPG_PRIVATE_KEY:-}"
unset GPG_PRIVATE_KEY
[ -n "$key" ] || fail "The signing key is not set."
[ -n "${BOT_EMAIL:-}" ] || fail "The bot email is not set."

mkdir -m 700 "$GNUPGHOME" || fail "The keyring already exists."
printf '%s\n' "$key" | gpg --batch --quiet --import || fail "The signing key cannot be imported."
unset key

listing="$(gpg --batch --with-colons --list-secret-keys)"
[ "$(grep -c '^sec:' <<< "$listing")" -eq 1 ] || fail "Expected exactly one signing key."
awk -F: -v address="<$BOT_EMAIL>" '
  $1 == "uid" && substr($10, length($10) - length(address) + 1) == address { found = 1 }
  END { exit !found }' <<< "$listing" || fail "The signing key does not belong to the bot email."
fingerprint="$(awk -F: '$1 == "fpr" { print $10; exit }' <<< "$listing")"

git config --local gpg.format openpgp
git config --local user.name axeptio-bot
git config --local user.email "$BOT_EMAIL"
git config --local user.signingkey "$fingerprint"
git config --local commit.gpgsign true
git config --local tag.gpgsign true
