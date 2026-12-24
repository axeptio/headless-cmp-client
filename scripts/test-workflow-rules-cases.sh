#!/usr/bin/env bash
# shellcheck disable=SC2016
set -u

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
n=0

check() {
  local reason="$1" file="$2" edit="$3" dir="$4" out status
  mkdir -p "$dir/.github"
  cp -R "$root/.github/workflows" "$root/.github/scripts" "$dir/.github/"
  if ! (cd "$dir/.github/workflows" && FILE="$file" ruby -e "s = File.read(ENV['FILE']); t = s.dup; $edit; abort 'edit changed nothing' if s == t && File.exist?(ENV['FILE']); File.write(ENV['FILE'], t) if File.exist?(ENV['FILE'])"); then
    printf 'FAIL %s (edit failed)\n' "$reason"
    return
  fi
  out="$(bash "$root/scripts/test-workflow-rules.sh" "$dir")"
  status=$?
  if [ "$status" -ne 0 ] && grep -qF "$reason" <<<"$out"; then
    printf 'ok   %s: %s\n' "$file" "$reason"
  else
    printf 'FAIL %s: want "%s", exit %d\n%s\n' "$file" "$reason" "$status" "$out"
  fi
}

expect() {
  n=$((n + 1))
  check "$@" "$work/$n" > "$work/$n.log" 2>&1 &
  [ $((n % 6)) -ne 0 ] || wait
}

auto='auto-release.yml'
release='create-release-pr.yml'
ref="github.ref == 'refs/heads/master'"

expect 'uses secrets on pull_request' $release 't.sub!("  workflow_dispatch:", "  workflow_dispatch:\n  pull_request:")'
expect 'action not pinned by SHA' $auto 't.sub!(/import-gpg@\h+/, "import-gpg@v7")'
expect 'without a master ref condition' $auto "t.sub!(\"$ref && needs\", 'needs')"
expect 'expression inside a script' $auto 't.sub!("run: .github/scripts/release/create-tag.sh", "run: echo ${{ github.actor }}")'
expect 'checkout keeps credentials' $release 't.sub!(/fetch-depth: 0\n\s+persist-credentials: false/, "fetch-depth: 0")'
expect 'references tech-scripts' $auto 't.sub!("fetch-depth: 0", "repository: axeptio/tech-scripts")'
expect 'secrets in the job env' $auto 't.sub!("needs: gate\n", "needs: gate\n    env:\n      T: ${{ secrets.BOT_GITHUB_TOKEN }}\n")'
expect 'no weekly schedule' $release 't.sub!("0 8 * * 1", "0 8 * * 2")'
expect 'follows a branch' $auto 't.sub!("ref: ${{ github.sha }}", "ref: master")'
expect 'without a master ref condition' $auto "t.sub!(\"$ref && needs\", \"$ref || needs\")"
expect 'without a master ref condition' $auto "t.sub!(\"$ref && needs\", \"always() || $ref && needs\")"
expect 'without a master ref condition' $auto "t.sub!(\"$ref && needs\", \"!($ref) && needs\")"
expect 'uses secrets on pull_request' check-doc-versions.yml 't.sub!("run: bash scripts/check-doc-versions.sh", "run: bash scripts/check-doc-versions.sh\n        env:\n          ALL: ${{ toJSON(secrets) }}")'
expect 'extra.yaml: uses secrets on pull_request' master-source-guard.yml 'File.write("extra.yaml", "on: pull_request\njobs:\n  a:\n    steps:\n      - run: x\n        env:\n          T: ${{ secrets.BOT_GITHUB_TOKEN }}\n"); t << "\n"'
expect 'must check out develop at the root and github.sha in .automation' $release 't.sub!("ref: ${{ github.sha }}", "ref: develop")'
expect 'must check out develop at the root and github.sha in .automation' $release 't.sub!("path: .automation", "path: .tools")'
expect 'must check out github.sha only' $auto 't.sub!("ref: ${{ github.sha }}", "ref: develop")'
expect 'runs code from outside the reviewed scripts' $release 't.sub!("run: .automation/.github/scripts/release/check-source.sh", "run: .github/scripts/release/check-source.sh")'
expect 'runs code from outside the reviewed scripts' $release 't.sub!("run: .automation/.github/scripts/release/check-source.sh", "run: .automation/.github/scripts/release/check-source.sh && npm ci")'
expect 'runs code from outside the reviewed scripts' $auto 't.sub!("run: .github/scripts/release/create-tag.sh", "run: npm ci")'
expect 'uses an action that is not allowed with bot secrets' $release 't.sub!(/uses: crazy-max\/ghaction-import-gpg/, "uses: orhun/git-cliff-action")'

expect 'auto-release.yml/release: uses secrets outside the release environment' $auto 't.sub!("    environment: release\n", "")'
expect 'create-release-pr.yml/create-pr: uses secrets outside the release environment' $release 't.sub!("    environment: release\n", "")'
expect 'uses secrets outside the release environment' $auto 't.sub!("environment: release\n", "environment: staging\n")'

push='../scripts/release/publish-pr.sh'
expect 'publish-pr.sh: can print the token in the public logs' $push 't.sub!("set -euo pipefail", "set -euxo pipefail")'
expect 'publish-pr.sh: can print the token in the public logs' $push 't.sub!("set -euo pipefail", "set -euo pipefail\nset -x")'
expect 'publish-pr.sh: can print the token in the public logs' $push 't.sub!("set -euo pipefail", "set -euo pipefail -o xtrace")'
expect 'publish-pr.sh: can print the token in the public logs' $push 't.sub!("env bash", "env -S bash -x")'
expect 'publish-pr.sh: can print the token in the public logs' $push 't.sub!("git push", "GIT_TRACE=1 git push")'
expect 'publish-pr.sh: can print the token in the public logs' $push 't.sub!("git push", "GIT_TRACE_CURL=1 git push")'
expect 'publish-pr.sh: can print the token in the public logs' $push 't.sub!("git push", "GIT_CURL_VERBOSE=1 git push")'
expect 'publish-pr.sh: can print the token in the public logs' $push 't.sub!("gh pr create", "GH_DEBUG=api gh pr create")'
expect 'auto-release.yml: can print the token in the public logs' $auto 't.sub!("  SOURCE_BRANCH: develop", "  GH_DEBUG: api\n  SOURCE_BRANCH: develop")'

wait
failures=0
for i in $(seq 1 "$n"); do
  cat "$work/$i.log"
  grep -q '^ok ' "$work/$i.log" || failures=$((failures + 1))
done
printf '\n%d case(s), %d failed.\n' "$n" "$failures"
[ "$failures" -eq 0 ]
