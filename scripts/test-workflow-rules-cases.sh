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
  if ! (cd "$dir/.github/workflows" && FILE="$file" ruby -e "def pub(t, a, b) i = t.index(%(\n  publish:)); t[i..] = t[i..].sub(a) { b } end; s = File.read(ENV['FILE']); t = s.dup; $edit; abort 'edit changed nothing' if s == t && File.exist?(ENV['FILE']); File.write(ENV['FILE'], t) if File.exist?(ENV['FILE'])"); then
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
expect 'action not pinned by SHA' $auto 't.sub!(/app-token@\h+/, "app-token@v3")'
expect 'without a master ref condition' $auto "pub(t, \"$ref && needs\", 'needs')"
expect 'expression inside a script' $auto 't.sub!("run: .github/scripts/release/create-tag.sh", "run: echo ${{ github.actor }}")'
expect 'checkout keeps credentials' $release 't.sub!(/fetch-depth: 0\n\s+persist-credentials: false/, "fetch-depth: 0")'
expect 'references tech-scripts' $auto 't.sub!("fetch-depth: 0", "repository: axeptio/tech-scripts")'
expect 'secrets in the job env' $auto 'pub(t, "    env:\n", "    env:\n      T: ${{ secrets.RELEASE_APP_PRIVATE_KEY }}\n")'
expect 'no weekly schedule' $release 't.sub!("0 8 * * 1", "0 8 * * 2")'
expect 'follows a branch' $auto 't.sub!("ref: ${{ github.sha }}", "ref: master")'
expect 'without a master ref condition' $auto "pub(t, \"$ref && needs\", \"$ref || needs\")"
expect 'without a master ref condition' $auto "pub(t, \"$ref && needs\", \"always() || $ref && needs\")"
expect 'without a master ref condition' $auto "pub(t, \"$ref && needs.gate.outputs.enabled == 'true'\", \"\${{ !($ref) && needs.gate.outputs.enabled == 'true' }}\")"
expect 'uses secrets on pull_request' check-doc-versions.yml 't.sub!("run: bash scripts/check-doc-versions.sh", "run: bash scripts/check-doc-versions.sh\n        env:\n          ALL: ${{ toJSON(secrets) }}")'
expect 'extra.yaml: uses secrets on pull_request' master-source-guard.yml 'File.write("extra.yaml", "on: pull_request\njobs:\n  a:\n    steps:\n      - run: x\n        env:\n          T: ${{ secrets.BOT_GITHUB_TOKEN }}\n"); t << "\n"'
expect 'must check out develop at the root and github.sha in .automation' $release 't.sub!("ref: ${{ github.sha }}", "ref: develop")'
expect 'must check out develop at the root and github.sha in .automation' $release 't.sub!("path: .automation", "path: .tools")'
expect 'must check out github.sha only' $auto 't.sub!("ref: ${{ github.sha }}", "ref: develop")'
expect 'runs code from outside the reviewed scripts' $release 't.sub!("run: .automation/.github/scripts/release/check-source.sh", "run: .github/scripts/release/check-source.sh")'
expect 'runs code from outside the reviewed scripts' $release 't.sub!("run: .automation/.github/scripts/release/check-source.sh", "run: .automation/.github/scripts/release/check-source.sh && npm ci")'
expect 'runs code from outside the reviewed scripts' $auto 't.sub!("run: .github/scripts/release/create-tag.sh", "run: npm ci")'
expect 'publish: must use only actions/checkout' $release 't.sub!("uses: actions/create-github-app-token", "uses: orhun/git-cliff-action")'

expect 'auto-release.yml/publish: uses secrets outside the release environment' $auto 't.sub!("    environment: release\n", "")'
expect 'create-release-pr.yml/publish: uses secrets outside the release environment' $release 't.sub!("    environment: release\n", "")'
expect 'uses secrets outside the release environment' $auto 't.sub!("environment: release\n", "environment: staging\n")'

gate="needs.gate.outputs.enabled == 'true'"
expect 'must run only on master with the gate on' $auto "pub(t, \"$ref && $gate\", \"$ref\")"
expect 'must run only on master with the gate on' $auto "pub(t, \"$ref && $gate\", \"always() && $ref && $gate\")"
expect 'must run only on master with the gate on' $auto "pub(t, \"$ref && $gate\", \"$ref && $gate || github.actor == 'x'\")"
expect 'uses pull_request_target' check-doc-versions.yml 't.sub!("  pull_request:", "  pull_request_target:")'
expect 'uses secrets on a push outside master' $auto 't.sub!("branches: [master]", "branches: [master, develop]")'
expect 'secrets in the workflow env' $auto 't.sub!("  SOURCE_BRANCH: develop", "  T: ${{ secrets.BOT_EMAIL }}\n  SOURCE_BRANCH: develop")'
expect 'calls a reusable workflow' $auto 't << "\n  other:\n    uses: ./.github/workflows/x.yml\n    secrets: inherit\n"'
expect 'auto-release.yml: no job uses the bot secrets' $auto 't.gsub!(/\$\{\{ secrets\.\w+ \}\}/, "x")'
expect 'check-doc-versions.yml/check/actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683: checkout keeps credentials' check-doc-versions.yml 't.gsub!("persist-credentials: false", "persist-credentials: true"); t.sub!("fetch-depth: 0", "fetch-depth: 1")'
expect 'has no read-only permissions' check-doc-versions.yml 't.sub!("permissions:\n  contents: read\n", "")'
expect 'has no read-only permissions' check-doc-versions.yml 't.sub!("contents: read", "contents: write")'
expect 'has no read-only permissions' check-doc-versions.yml 't.sub!("permissions:\n  contents: read\n", "permissions: write-all\n")'
expect 'raises the job permissions' check-doc-versions.yml 't.sub!("    runs-on: ubuntu-latest\n", "    runs-on: ubuntu-latest\n    permissions:\n      contents: write\n")'
expect 'checkout option not allowed in a release job: repository' $auto 't.sub!("fetch-depth: 0", "fetch-depth: 0\n          repository: evil/fork")'
expect 'step option not allowed in a release job: working-directory' $auto 't.sub!("run: .github/scripts/release/create-tag.sh", "working-directory: x\n        run: .github/scripts/release/create-tag.sh")'
expect 'step option not allowed in a release job: shell' $auto 't.sub!("run: .github/scripts/release/create-tag.sh", "shell: ./x {0}\n        run: .github/scripts/release/create-tag.sh")'
expect 'step option not allowed in a release job: continue-on-error' $auto 't.sub!("run: .github/scripts/release/create-tag.sh", "continue-on-error: true\n        run: .github/scripts/release/create-tag.sh")'
expect 'job option not allowed in a release job: container' $auto 't.sub!("    environment: release\n", "    environment: release\n    container: evil/image\n")'
expect 'release job must run on ubuntu-24.04' $auto 'pub(t, "ubuntu-24.04", "self-hosted")'
expect 'sets workflow defaults' $auto 't.sub!("jobs:\n", "defaults:\n  run:\n    shell: ./x {0}\njobs:\n")'

load='${{ steps.artifact.outputs.version }}'
expect 'auto-release.yml/build: must run only on master with the gate on' $auto "t.sub!(\"$ref && $gate\", \"always()\")"
expect 'build: only publish may read a secret' $release 't.sub!("        run: .automation/.github/scripts/release/next-version.sh", "        env:\n          T: ${{ secrets.RELEASE_APP_PRIVATE_KEY }}\n        run: .automation/.github/scripts/release/next-version.sh")'
expect 'build: only publish may read a secret' $release 't.sub!("        run: .automation/.github/scripts/release/next-version.sh", "        env:\n          T: ${{ github.token }}\n        run: .automation/.github/scripts/release/next-version.sh")'
expect 'build: only publish may read a secret' $release 't.sub!("    outputs:\n      skip", "    environment: release\n    outputs:\n      skip")'
expect 'build: must use only actions/checkout, actions/upload-artifact' $release 't.sub!("actions/upload-artifact@", "evil/upload-artifact@")'
expect 'jobs must be gate, build and publish' $auto 't << "\n  extra:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: x\n"'
expect 'scripts must run in the reviewed order' $auto 't.sub!("check-release.sh", "resolve-version.sh")'
expect 'scripts must run in the reviewed order' $release 'pub(t, "bump-version.sh", "install-git-cliff.sh")'
expect 'create-release-pr.yml/publish: scripts must run in the reviewed order' $release 'pub(t, /      - name: Check that develop can still be released\n.*?\n\n/m, "")'
expect 'reads another secret: secrets.BOT_GITHUB_TOKEN' $auto 't.sub!("secrets.RELEASE_GPG_PRIVATE_KEY", "secrets.BOT_GITHUB_TOKEN")'
expect 'the token must cover this repository only' $auto 't.sub!("          repositories: headless-cmp-client\n", "")'
expect 'the token must cover this repository only' $auto 't.sub!("permission-contents: write", "permission-contents: write\n          permission-administration: write")'
expect 'Authenticate git: has a credential it does not need' $auto 't.sub!("        run: .github/scripts/release/git-auth.sh", "        env:\n          GIT_AUTH_TOKEN: ${{ steps.token.outputs.token }}\n        run: .github/scripts/release/git-auth.sh")'
expect 'Create the release branch: has a credential it does not need' $release 't.sub!("        id: branch\n", "        id: branch\n        env:\n          GIT_AUTH_TOKEN: ${{ steps.token.outputs.token }}\n")'
expect 'gives a credential to an action' $auto 'pub(t, "          fetch-depth: 0\n", "          fetch-depth: ${{ secrets.RELEASE_APP_PRIVATE_KEY }}\n")'
expect 'must validate the artifact it downloads' $auto 'pub(t, "path: ${{ runner.temp }}/release", "path: ${{ runner.temp }}/other")'
expect 'must validate the artifact it downloads' $auto 'pub(t, "ARTIFACT_DIR: ${{ runner.temp }}/release", "ARTIFACT_DIR: ${{ runner.temp }}/other")'
expect 'uses a build output without validation' $release 'pub(t, "BRANCH_NAME: ${{ steps.branch.outputs.branch_name }}", "BRANCH_NAME: ${{ needs.build.outputs.branch }}")'
expect 'the version must come from the validated artifact' $auto "t.sub!('VERSION: $load', 'VERSION: v9.9.9')"
expect 'the signing key must stay in memory' $auto 't.sub!("/dev/shm/release-gnupg", "/home/runner/.gnupg")'
expect 'the signing key must always be removed last' $release 't.sub!("        if: always()\n", "")'
expect 'a step before the last one is conditional' $auto 'pub(t, "        id: artifact\n", "        id: artifact\n        if: false\n")'

tag='        env:\n          GIT_AUTH_TOKEN'
expect 'publish/Create or check the signed tag: variable not allowed: BASH_ENV' $auto "t.sub!(\"$tag\", \"        env:\n          BASH_ENV: ./docs/x.sh\n          GIT_AUTH_TOKEN\")"
expect 'publish/Create a token for this repository: variable not allowed: NODE_OPTIONS' $auto 't.sub!("        id: token\n", "        id: token\n        env:\n          NODE_OPTIONS: --require ./docs/x.js\n")'
expect 'publish/Check that develop can still be released: variable not allowed: PATH' $release 't.sub!("can still be released\n", "can still be released\n        env:\n          PATH: ./docs\n")'
expect 'publish/job: variable not allowed: BASH_ENV' $release 't.sub!("      GNUPGHOME:", "      BASH_ENV: ./docs/x.sh\n      GNUPGHOME:")'
expect 'publish/workflow: variable not allowed: BASH_ENV' $auto 't.sub!("  SOURCE_BRANCH:", "  BASH_ENV: ./docs/x.sh\n  SOURCE_BRANCH:")'
expect 'publish/workflow: variable not allowed: NODE_OPTIONS' $release 't.sub!("  SOURCE_BRANCH:", "  NODE_OPTIONS: --require ./docs/x.js\n  SOURCE_BRANCH:")'
expect 'publish/workflow: variable not allowed: TARGET_BRANCH' $release 't.sub!("TARGET_BRANCH: master", "TARGET_BRANCH: develop")'
expect 'publish/Publish the GitHub Release: variable not allowed: NOTES_FILE' $auto 'pub(t, /GH_TOKEN: .*\n.*\n +NOTES_FILE: .*/, "GH_TOKEN: ${{ steps.token.outputs.token }}\n          VERSION: ${{ steps.artifact.outputs.version }}\n          NOTES_FILE: README.md")'
expect 'publish/Push the branch and open or update the PR: variable not allowed: ASSIGNEES' $release 't.sub!("ASSIGNEES: rq-axeptio", "ASSIGNEES: $(id) rq-axeptio")'
recheck='can still be released\n'
expect 'Check that develop can still be released: step option not allowed in a release job: continue-on-error' $release "t.sub!(\"$recheck\", \"${recheck}        continue-on-error: true\n\")"
expect 'create-release-pr.yml/publish: a step before the last one is conditional' $release "t.sub!(\"$recheck\", \"${recheck}        if: needs.build.result != 'success'\n\")"
expect 'create-release-pr.yml/publish: job option not allowed in a release job: continue-on-error' $release 'pub(t, "    environment: release\n", "    environment: release\n    continue-on-error: true\n")'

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
