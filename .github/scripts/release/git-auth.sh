#!/usr/bin/env bash
set -euo pipefail

scope="credential.https://github.com.helper"
git config --local --replace-all credential.helper ''
git config --local --replace-all "$scope" ''
# shellcheck disable=SC2016
git config --local --add "$scope" \
  '!f() { echo username=x-access-token; echo "password=${GIT_AUTH_TOKEN}"; }; f'
