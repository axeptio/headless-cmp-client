#!/usr/bin/env bash
# Guard the retry policy for ConfigFetchFailed in the native guides (MSK-529).
#
# Fails when:
#   1. docs/guides/native-android.md has no "###" section about retrying;
#   2. that section does not name Network, InvalidAuthToken, ConfigurationUnavailable
#      and a maximum number of attempts, or its snippet does not wait for a validated
#      network (NET_CAPABILITY_VALIDATED), matches the ConfigFetchFailed object with "is",
#      or initialises the SDK without projectId and token;
#   3. the ConfigFetchFailed rows of the Android status table and troubleshooting table
#      do not link to that section;
#   4. docs/guides/native-ios.md does not link to that section;
#   5. a "##" heading of either guide changed. axeptio-skills links to them.
#
# Usage: scripts/check-retry-policy.sh [repo root]   (default: the repo holding this script)
set -u

root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$root" || exit 2

android=docs/guides/native-android.md
ios=docs/guides/native-ios.md

failures=0
fail() {
  printf 'FAIL: %s\n' "$1"
  if [ -n "${2:-}" ]; then printf '%s\n' "$2" | sed 's/^/  /'; fi
  failures=$((failures + 1))
}

# 1. The retry section: the first "###" heading that names a retry.
heading=$(grep -m1 -E '^### .*[Rr]etry' "$android" || true)
anchor=""
section=""
if [ -z "$heading" ]; then
  fail "$android has no \"###\" section about retrying after ConfigFetchFailed"
else
  # GitHub anchor: lower case, drop punctuation, spaces to hyphens.
  anchor=$(printf '%s' "${heading#\#\#\# }" | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9 _-]//g; s/ /-/g')
  # The section runs to the next heading of level 1 to 3.
  section=$(awk -v h="$heading" '
    $0 == h { on = 1; print; next }
    on && /^#{1,3} / { exit }
    on { print }
  ' "$android")
fi

# 2. The section names the errors and a maximum number of attempts.
if [ -n "$section" ]; then
  for word in Network InvalidAuthToken ConfigurationUnavailable; do
    printf '%s\n' "$section" | grep -qF "$word" \
      || fail "the retry section of $android does not name $word"
  done
  printf '%s\n' "$section" | grep -qiE 'maxAttempts *= *[0-9]+|at most [0-9]+ attempts' \
    || fail "the retry section of $android does not give a maximum number of attempts"
  # NET_CAPABILITY_INTERNET alone does not mean the device is online (captive portal).
  snippet=$(printf '%s\n' "$section" | awk '/^```kotlin/ { on = 1; next } /^```/ { on = 0 } on')
  printf '%s\n' "$snippet" | grep -qF 'NET_CAPABILITY_VALIDATED' \
    || fail "the retry snippet of $android does not wait for NET_CAPABILITY_VALIDATED"
  # ConsentStatus.ConfigFetchFailed is an object in the 1.5.0 SDK: match it, do not type-check it.
  hits=$(printf '%s\n' "$snippet" | grep -nE 'is +(ConsentStatus\.)?ConfigFetchFailed' || true)
  if [ -n "$hits" ]; then
    fail "the retry snippet of $android uses \"is\" on the ConfigFetchFailed object" "$hits"
  fi
  # The snippet replaces the initialize() call of Initialise, so it must set the same settings.
  for setting in projectId token; do
    printf '%s\n' "$snippet" | grep -qE "^ +$setting += " \
      || fail "the retry snippet of $android does not set $setting when it initialises the SDK"
  done
fi

# 3. The ConfigFetchFailed rows of the Android tables link to the section.
if [ -n "$anchor" ]; then
  rows=$(grep -E '^\| *`ConfigFetchFailed`' "$android" || true)
  count=$(printf '%s\n' "$rows" | grep -c . || true)
  linked=$(printf '%s\n' "$rows" | grep -cF "](#$anchor)" || true)
  if [ "$count" -lt 2 ] || [ "$linked" -ne "$count" ]; then
    fail "a ConfigFetchFailed row of $android does not link to #$anchor" "$rows"
  fi
fi

# 4. The iOS guide links to the section.
if [ -n "$anchor" ]; then
  grep -qF "](./native-android.md#$anchor)" "$ios" \
    || fail "$ios does not link to ./native-android.md#$anchor"
fi

# 5. The "##" headings are unchanged.
expected='## Versions
## Requirements
## Install
## Initialise
## Show consent
## Read and share consent
## Events
## Accessibility
## Reference
## Troubleshooting'
for guide in "$android" "$ios"; do
  actual=$(grep -E '^## ' "$guide")
  if [ "$actual" != "$expected" ]; then
    fail "the \"##\" headings of $guide changed; axeptio-skills links to them" \
      "$(diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual"))"
  fi
done

if [ "$failures" -gt 0 ]; then
  printf '\n%d check(s) failed. See the retry policy in %s.\n' "$failures" "$android"
  exit 1
fi
echo "OK: $android defines the retry policy (#$anchor), and $ios links to it."
