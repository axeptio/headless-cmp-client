import atexit
import json
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest
from datetime import datetime, timezone

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]

FAKE_GH = r'''#!/usr/bin/env python3
import json, os, pathlib, subprocess, sys
state = pathlib.Path(os.environ["GH_STATE"])
args = sys.argv[1:]
with open(state / "calls", "a") as f:
    f.write(json.dumps(args) + "\n")
if " ".join(args[:2]) == os.environ.get("GH_FAIL"):
    sys.exit(1)
def opt(name):
    return args[args.index(name) + 1] if name in args else None
if args[:2] == ["pr", "list"]:
    prs = json.loads((state / "prs").read_text())
    prs = [p for p in prs if p["baseRefName"] == opt("--base")]
    if opt("--head"):
        prs = [p for p in prs if p["headRefName"] == opt("--head")]
    sys.exit(subprocess.run(["jq", "-r", opt("--jq")], input=json.dumps(prs), text=True).returncode)
if args[:2] == ["pr", "create"]:
    print("https://github.com/o/r/pull/77")
if args[:2] == ["release", "view"]:
    sys.exit(0 if args[2] in (state / "releases").read_text().split() else 1)
'''


def today():
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")


class Repo(unittest.TestCase):
    template = None

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = pathlib.Path(tmp.name)
        self.work = self.tmp / "work"
        self.state = self.tmp / "gh"
        self.state.mkdir()
        (self.state / "releases").write_text("")
        self.prs()
        bindir = self.tmp / "bin"
        bindir.mkdir()
        (bindir / "gh").write_text(FAKE_GH)
        (bindir / "gh").chmod(0o755)
        if Repo.template is None:
            holder = tempfile.TemporaryDirectory()
            atexit.register(holder.cleanup)
            Repo.template = pathlib.Path(holder.name)
            subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", holder.name + "/key"], check=True)
        key = Repo.template / "key"
        (self.tmp / "gitconfig").write_text(
            "[user]\nname = bot\nemail = bot@example.com\nsigningkey = %s\n"
            "[gpg]\nformat = ssh\n[init]\ndefaultBranch = main\n[advice]\ndetachedHead = false\n" % key)
        self.env = {
            "PATH": f"{bindir}:{os.environ['PATH']}",
            "HOME": str(self.tmp),
            "GIT_CONFIG_GLOBAL": str(self.tmp / "gitconfig"),
            "GIT_CONFIG_NOSYSTEM": "1",
            "GH_STATE": str(self.state),
            "SOURCE_BRANCH": "develop",
            "TARGET_BRANCH": "main",
        }
        if (Repo.template / "work").exists():
            for name in ("origin", "work"):
                shutil.copytree(Repo.template / name, self.tmp / name)
            self.git("remote", "set-url", "origin", str(self.tmp / "origin"))
            return
        subprocess.run(["git", "init", "-q", "--bare", str(self.tmp / "origin")], env=self.env, check=True)
        subprocess.run(["git", "clone", "-q", str(self.tmp / "origin"), str(self.work)],
                       env=self.env, check=True, capture_output=True)
        self.commit("feat: initial")
        self.git("tag", "v1.0.0")
        self.git("push", "-q", "origin", "HEAD:main", "HEAD:develop", "v1.0.0")
        self.git("fetch", "-q", "origin")
        self.git("checkout", "-q", "-B", "develop", "origin/develop")
        for name in ("origin", "work"):
            shutil.copytree(self.tmp / name, Repo.template / name)

    def git(self, *args):
        r = subprocess.run(["git", *args], cwd=self.work, env=self.env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout.strip()

    def commit(self, message, **files):
        for name, text in files.items():
            (self.work / name.replace("_md", ".md")).write_text(text)
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", message)
        return self.git("rev-parse", "HEAD")

    def merge_to_main(self, message="Merge pull request"):
        self.git("checkout", "-q", "main")
        self.git("merge", "-q", "--no-ff", "develop", "-m", message)
        self.git("push", "-q", "origin", "main")
        return self.git("rev-parse", "HEAD")

    def prs(self, *prs):
        (self.state / "prs").write_text(json.dumps([
            {"number": n, "headRefName": head, "baseRefName": base, "isCrossRepository": fork}
            for n, head, base, fork in prs]))

    def calls(self, *prefix):
        path = self.state / "calls"
        calls = [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []
        return [c for c in calls if c[:len(prefix)] == list(prefix)]

    def run_script(self, name, code=0, **env):
        out = self.tmp / "output"
        out.write_text("")
        r = subprocess.run(["bash", str(HERE / name)], cwd=self.work, capture_output=True, text=True,
                           env={**self.env, "GITHUB_OUTPUT": str(out), **env})
        self.log = r.stdout + r.stderr
        self.assertEqual(r.returncode, code, self.log)
        return dict(line.split("=", 1) for line in out.read_text().splitlines())

    def remote(self, ref):
        return self.git("ls-remote", "origin", ref).split("\t")[0]


class GitAuth(Repo):
    def ask(self, host):
        r = subprocess.run(["git", "credential", "fill"], cwd=self.work, capture_output=True, text=True,
                           input=f"protocol=https\nhost={host}\n\n",
                           env={**self.env, "GIT_AUTH_TOKEN": "s3cret", "GIT_TERMINAL_PROMPT": "0"})
        return r.stdout

    def test_offers_the_token_to_github_only_and_never_stores_it(self):
        self.run_script("git-auth.sh", GIT_AUTH_TOKEN="s3cret")
        self.run_script("git-auth.sh", GIT_AUTH_TOKEN="s3cret")
        self.assertIn("password=s3cret", self.ask("github.com"))
        self.assertNotIn("s3cret", self.ask("example.com"))
        self.assertNotIn("s3cret", (self.work / ".git/config").read_text())

    def test_fails_without_a_token(self):
        self.run_script("git-auth.sh", code=1)


class CheckSource(Repo):
    def test_no_new_commits(self):
        self.assertEqual(self.run_script("check-source.sh"), {"has_changes": "false"})

    def test_new_commits(self):
        self.commit("fix: a")
        self.assertEqual(self.run_script("check-source.sh"), {"has_changes": "true"})

    def test_behind_fails_and_asks_for_a_back_merge(self):
        self.commit("fix: a")
        self.merge_to_main()
        self.git("checkout", "-q", "develop")
        self.assertEqual(self.run_script("check-source.sh", code=1), {})
        self.assertIn("Back-merge main into develop", self.log)

    def test_fails_while_the_last_release_is_not_tagged(self):
        self.commit("chore: update changelog for v1.1.0", CHANGELOG_md=LOG)
        self.merge_to_main()
        self.git("checkout", "-q", "develop")
        self.git("merge", "-q", "--ff-only", "main")
        self.commit("fix: a")
        self.assertEqual(self.run_script("check-source.sh", code=1), {})
        self.assertIn("v1.1.0", self.log)
        self.git("tag", "v1.1.0", "main")
        self.assertEqual(self.run_script("check-source.sh"), {"has_changes": "true"})


class CreateBranch(Repo):
    def test_creates_the_dated_branch_at_the_source(self):
        sha = self.commit("fix: a")
        out = self.run_script("create-branch.sh")
        self.assertEqual(out, {"branch_name": f"release/{today()}"})
        self.assertEqual(self.git("rev-parse", "HEAD"), sha)
        self.assertEqual(self.git("branch", "--show-current"), out["branch_name"])

    def test_resets_an_existing_branch_to_the_source(self):
        self.git("push", "-q", "origin", f"HEAD:refs/heads/release/{today()}")
        sha = self.commit("fix: late")
        self.run_script("create-branch.sh")
        self.assertEqual(self.git("rev-parse", "HEAD"), sha)

    def test_fails_when_the_remote_cannot_be_read(self):
        self.git("remote", "set-url", "origin", str(self.tmp / "missing"))
        self.run_script("create-branch.sh", code=1)


class DetermineVersion(Repo):
    def test_new_version(self):
        self.assertEqual(self.run_script("determine-version.sh", RAW_VERSION=" v1.1.0\n"),
                         {"skip": "false", "version": "v1.1.0"})

    def test_nothing_to_release(self):
        for raw in ("", "null", "v1.0.0"):
            with self.subTest(raw=raw):
                self.assertEqual(self.run_script("determine-version.sh", RAW_VERSION=raw), {"skip": "true"})
                self.assertIn("::notice::", self.log)

    def test_rejects_anything_else(self):
        for raw in ("1.1.0", "v1.1", "v1.1.0;id", "v1.1.0-rc.1"):
            with self.subTest(raw=raw):
                self.assertEqual(self.run_script("determine-version.sh", code=1, RAW_VERSION=raw), {})


class ResetChangelog(Repo):
    def test_restores_the_target_version(self):
        self.commit("docs: log", CHANGELOG_md="released\n")
        self.merge_to_main()
        self.git("checkout", "-q", "develop")
        self.commit("docs: edit", CHANGELOG_md="stale\nreleased\n")
        self.run_script("reset-changelog.sh")
        self.assertEqual((self.work / "CHANGELOG.md").read_text(), "released\n")

    def test_starts_empty_when_the_target_has_none(self):
        (self.work / "CHANGELOG.md").write_text("stale\n")
        self.run_script("reset-changelog.sh")
        self.assertEqual((self.work / "CHANGELOG.md").read_text(), "")


class PublishPr(Repo):
    def setUp(self):
        super().setUp()
        self.branch = self.run_script("create-branch.sh")["branch_name"]
        self.notes = self.tmp / "notes.md"
        self.notes.write_text("### Fixed\n\n- a $(id) `b`\n")

    def publish(self, **env):
        (self.work / "CHANGELOG.md").write_text("## [1.0.1]\n")
        (self.work / "stray").write_text("x")
        self.run_script("publish-pr.sh", VERSION="v1.0.1", BRANCH_NAME=self.branch,
                        NOTES_FILE=str(self.notes), **env)

    def test_requests_the_configured_people(self):
        self.publish(ASSIGNEES="a, b", REVIEWERS="c")
        self.assertEqual(self.calls("pr", "create")[0][-4:], ["--assignee", "a,b", "--reviewer", "c"])

    def test_a_rerun_finishes_after_the_pr_creation_failed(self):
        self.publish(code=1, GH_FAIL="pr create")
        self.git("checkout", "-q", "develop")
        self.run_script("create-branch.sh")
        self.publish()
        self.assertEqual(self.remote(f"refs/heads/{self.branch}"), self.git("rev-parse", "HEAD"))
        self.assertEqual(len(self.calls("pr", "create")), 2)

    def test_pushes_a_signed_commit_and_opens_the_pr(self):
        self.publish()
        self.assertEqual(self.remote(f"refs/heads/{self.branch}"), self.git("rev-parse", "HEAD"))
        self.assertIn("gpgsig", self.git("cat-file", "commit", "HEAD"))
        self.assertEqual(self.git("log", "-1", "--format=%s"), "chore: update changelog for v1.0.1")
        self.assertEqual(self.git("show", "--name-only", "--format=", "HEAD"), "CHANGELOG.md")
        self.assertEqual(self.calls("pr", "create"), [[
            "pr", "create", "--base", "main", "--head", self.branch, "--title", "chore(release): v1.0.1",
            "--body", "Release v1.0.1\n\nMerge with a merge commit.\n\n### Fixed\n\n- a $(id) `b`"]])

    def test_updates_the_open_pr_on_a_same_day_run(self):
        self.prs((5, self.branch, "main", False))
        self.publish()
        self.assertEqual(self.calls("pr", "create"), [])
        self.assertEqual(self.calls("pr", "edit")[0][:3], ["pr", "edit", "5"])
        self.assertNotIn("::warning::", self.log)

    def test_ignores_a_fork_pr_with_the_same_branch_name(self):
        self.prs((6, self.branch, "main", True))
        self.publish()
        self.assertEqual(self.calls("pr", "edit"), [])
        self.assertEqual(len(self.calls("pr", "create")), 1)

    def test_warns_about_an_older_open_release_pr(self):
        self.prs((4, "release/2020-01-06", "main", False), (3, "release/2020-01-13", "main", True),
                 (2, "hotfix/x", "main", False))
        self.publish()
        warnings = [line for line in self.log.splitlines() if line.startswith("::warning::")]
        self.assertEqual(len(warnings), 1)
        self.assertIn("#4 (release/2020-01-06)", warnings[0])
        self.assertEqual(len(self.calls("pr", "create")), 1)


LOG = "# Changelog\n\n## [1.1.0] - 2026-01-02\n\n### Added\n\n- b\n\n## [1.0.0] - 2026-01-01\n\n- a\n"


class ResolveVersion(Repo):
    def test_reads_the_top_section(self):
        (self.work / "CHANGELOG.md").write_text(LOG)
        notes = self.tmp / "notes.md"
        self.assertEqual(self.run_script("resolve-version.sh", NOTES_FILE=str(notes)), {"version": "v1.1.0"})
        self.assertEqual(notes.read_text().strip(), "### Added\n\n- b")

    def test_fails_without_a_changelog(self):
        self.run_script("resolve-version.sh", code=1, NOTES_FILE=str(self.tmp / "n"))
        self.assertIn("::error::", self.log)

    def test_fails_without_a_version(self):
        for text in ("# Changelog\n", "## [Unreleased]\n", "## [1.1.0;id]\n"):
            with self.subTest(text=text):
                (self.work / "CHANGELOG.md").write_text(text)
                self.run_script("resolve-version.sh", code=1, NOTES_FILE=str(self.tmp / "n"))


class CreateTag(Repo):
    def test_tags_the_merge_that_introduced_the_section(self):
        self.commit("chore: update changelog for v1.1.0", CHANGELOG_md=LOG)
        merge = self.merge_to_main()
        self.commit("fix: hotfix", CHANGELOG_md=LOG.replace("- b", "- b, reworded"))
        self.git("push", "-q", "origin", "main")
        self.run_script("create-tag.sh", VERSION="v1.1.0")
        self.assertEqual(self.git("rev-parse", "v1.1.0^{commit}"), merge)
        self.assertIn("BEGIN SSH SIGNATURE", self.git("cat-file", "tag", "v1.1.0"))
        self.assertEqual(self.remote("refs/tags/v1.1.0"), self.git("rev-parse", "v1.1.0"))

    def test_keeps_an_existing_tag(self):
        before = self.remote("refs/tags/v1.0.0")
        self.run_script("create-tag.sh", VERSION="v1.0.0")
        self.assertEqual(self.remote("refs/tags/v1.0.0"), before)

    def test_a_rerun_finishes_after_the_push_was_refused(self):
        self.commit("chore: update changelog for v1.1.0", CHANGELOG_md=LOG)
        merge = self.merge_to_main()
        hook = self.tmp / "origin/hooks/pre-receive"
        hook.write_text("#!/bin/sh\nexit 1\n")
        hook.chmod(0o755)
        self.run_script("create-tag.sh", code=1, VERSION="v1.1.0")
        self.assertEqual(self.remote("refs/tags/v1.1.0"), "")
        hook.unlink()
        self.run_script("create-tag.sh", VERSION="v1.1.0")
        self.assertEqual(self.remote("refs/tags/v1.1.0^{}"), merge)

    def test_fails_when_no_commit_introduced_the_section(self):
        self.run_script("create-tag.sh", code=1, VERSION="v9.9.9")


class PublishRelease(Repo):
    def test_creates_the_release_from_the_tag(self):
        self.run_script("publish-release.sh", VERSION="v1.1.0", NOTES_FILE="notes.md")
        self.assertEqual(self.calls("release", "create"), [[
            "release", "create", "v1.1.0", "--verify-tag", "--title", "v1.1.0",
            "--notes-file", "notes.md"]])

    def test_keeps_an_existing_release(self):
        (self.state / "releases").write_text("v1.1.0")
        self.run_script("publish-release.sh", VERSION="v1.1.0", NOTES_FILE="notes.md")
        self.assertEqual(self.calls("release", "create"), [])


class SyncBack(Repo):
    def setUp(self):
        super().setUp()
        self.branch = f"sync/main-to-develop-{today()}"

    def sync(self, **env):
        self.run_script("sync-back.sh", VERSION="v1.1.0", **env)

    def test_requests_the_configured_people(self):
        self.commit("fix: a")
        self.merge_to_main()
        self.sync(ASSIGNEES="a")
        call = self.calls("pr", "create")[0]
        self.assertIn("Merge with a merge commit", call[call.index("--body") + 1])
        self.assertEqual(call[-2:], ["--assignee", "a"])

    def test_a_rerun_finishes_after_the_pr_creation_failed(self):
        self.commit("fix: a")
        self.merge_to_main()
        self.sync(code=1, GH_FAIL="pr create")
        shutil.rmtree(self.work)
        subprocess.run(["git", "clone", "-q", str(self.tmp / "origin"), str(self.work)], env=self.env, check=True)
        self.sync()
        self.assertEqual(len(self.calls("pr", "create")), 2)

    def test_does_nothing_when_the_source_contains_the_target(self):
        self.sync()
        self.assertEqual(self.calls(), [])

    def test_opens_a_pr_at_the_target_head(self):
        self.commit("fix: a")
        sha = self.merge_to_main()
        self.sync()
        self.assertEqual(self.remote(f"refs/heads/{self.branch}"), sha)
        call = self.calls("pr", "create")[0]
        self.assertEqual(call[2:8], ["--base", "develop", "--head", self.branch,
                                     "--title", "chore: sync main into develop after v1.1.0"])

    def test_ignores_a_fork_pr(self):
        self.commit("fix: a")
        self.merge_to_main()
        self.prs((8, "sync/main-to-develop-2020-01-01", "develop", True))
        self.sync()
        self.assertEqual(len(self.calls("pr", "create")), 1)

    def open_pr(self):
        self.commit("fix: a")
        old = self.merge_to_main()
        self.git("push", "-q", "origin", f"{old}:refs/heads/sync/main-to-develop-2020-01-01")
        self.prs((8, "sync/main-to-develop-2020-01-01", "develop", False))
        return old

    def test_fast_forwards_the_open_pr(self):
        self.open_pr()
        sha = self.commit("fix: hotfix")
        self.git("push", "-q", "origin", "main")
        self.sync()
        self.assertEqual(self.remote("refs/heads/sync/main-to-develop-2020-01-01"), sha)
        self.assertEqual(self.calls("pr", "create"), [])

    def test_never_overwrites_a_diverged_pr(self):
        old = self.open_pr()
        self.git("checkout", "-q", "--detach", old)
        resolved = self.commit("chore: resolve conflicts")
        self.git("push", "-q", "origin", "HEAD:refs/heads/sync/main-to-develop-2020-01-01")
        self.git("checkout", "-q", "main")
        self.commit("fix: hotfix")
        self.git("push", "-q", "origin", "main")
        self.sync()
        self.assertEqual(self.remote("refs/heads/sync/main-to-develop-2020-01-01"), resolved)
        self.assertIn("::warning::", self.log)
        self.assertEqual(self.calls("pr", "create"), [])


class InstallGitCliff(Repo):
    def install(self, code):
        curl = self.tmp / "bin/curl"
        curl.write_text('#!/bin/sh\nfor last; do :; done\necho tampered > "$last"\n')
        curl.chmod(0o755)
        path = self.tmp / "path"
        path.write_text("")
        self.run_script("install-git-cliff.sh", code=code, RUNNER_TEMP=str(self.tmp), GITHUB_PATH=str(path))
        return path.read_text()

    def test_refuses_an_archive_with_another_checksum(self):
        self.assertEqual(self.install(code=1), "")
        self.assertIn("FAILED", self.log)


@unittest.skipUnless(shutil.which("git-cliff") or os.environ.get("CI"), "git-cliff is not installed")
class Cliff(Repo):
    def bumped(self):
        return self.run_script("next-version.sh")["version"]

    def test_bump_per_commit_type(self):
        cases = {"feat: a": "v1.1.0", "feat(x)!: a": "v2.0.0", "fix: a": "v1.0.1", "docs: a": "v1.0.1",
                 "chore: a": "v1.0.1", "ci: a": "v1.0.0", "test: a": "v1.0.0", "style: a": "v1.0.0",
                 "chore: update changelog for v1.0.1": "v1.0.0",
                 "docs(compatibility): add the v0.3.0 row": "v1.0.0"}
        for message, version in cases.items():
            with self.subTest(message=message):
                self.git("reset", "-q", "--hard", "v1.0.0")
                self.commit(message)
                self.assertEqual(self.bumped(), version)

    def prepare(self):
        self.git("checkout", "-q", "-B", "develop", "origin/develop")
        self.run_script("check-source.sh")
        branch = self.run_script("create-branch.sh")["branch_name"]
        version = self.run_script("determine-version.sh", RAW_VERSION=self.bumped())["version"]
        self.run_script("reset-changelog.sh")
        notes = self.tmp / "notes.md"
        self.run_script("write-changelog.sh", VERSION=version, NOTES_FILE=str(notes))
        self.assertIn(notes.read_text().strip(), (self.work / "CHANGELOG.md").read_text())
        self.assertNotIn("# Changelog", notes.read_text())
        self.run_script("publish-pr.sh", VERSION=version, BRANCH_NAME=branch, NOTES_FILE=str(notes))
        return branch, version

    def land(self, message):
        self.git("checkout", "-q", "-B", "develop", "origin/develop")
        self.commit(message)
        self.git("push", "-q", "origin", "develop")

    def test_full_cycle(self):
        self.land("feat: first")
        branch, _ = self.prepare()
        self.prs((9, branch, "main", False))
        self.land("fix: late")
        branch, version = self.prepare()
        text = (self.work / "CHANGELOG.md").read_text()
        self.assertEqual(version, "v1.1.0")
        self.assertEqual(text.count("## [1.1.0]"), 1)
        self.assertIn("first", text)
        self.assertIn("late", text)
        self.assertEqual(len(self.calls("pr", "create")), 1)
        self.assertEqual(len(self.calls("pr", "edit")), 1)

        self.git("checkout", "-q", "-B", "main", "origin/main")
        self.git("merge", "-q", "--no-ff", branch, "-m", "Merge pull request #9")
        self.git("push", "-q", "origin", "main")
        notes = self.tmp / "release.md"
        self.assertEqual(self.run_script("resolve-version.sh", NOTES_FILE=str(notes)),
                         {"version": version})
        self.run_script("create-tag.sh", VERSION=version)
        self.prs()
        self.run_script("sync-back.sh", VERSION=version)
        self.git("push", "-q", "origin", "main:develop")

        self.git("fetch", "-q", "origin")
        self.git("checkout", "-q", "-B", "develop", "origin/develop")
        self.assertEqual(self.run_script("check-source.sh"), {"has_changes": "false"})
        self.land("fix: next")
        _, version = self.prepare()
        text = (self.work / "CHANGELOG.md").read_text()
        self.assertEqual(version, "v1.1.1")
        self.assertLess(text.index("## [1.1.1]"), text.index("## [1.1.0]"))
        self.assertEqual(text.count("first"), 1)
        self.assertEqual(text.count("# Changelog\n"), 1)


if __name__ == "__main__":
    unittest.main()
