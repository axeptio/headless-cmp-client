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
            (Repo.template / "signers").write_text(
                "bot@example.com " + (Repo.template / "key.pub").read_text())
        key = Repo.template / "key"
        (self.tmp / "gitconfig").write_text(
            "[user]\nname = bot\nemail = bot@example.com\nsigningkey = %s\n"
            "[gpg]\nformat = ssh\n[gpg \"ssh\"]\nallowedSignersFile = %s\n[init]\ndefaultBranch = main\n[advice]\ndetachedHead = false\n" % (key, Repo.template / "signers"))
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
        self.run_script("git-auth.sh")
        self.run_script("git-auth.sh")
        self.assertIn("password=s3cret", self.ask("github.com"))
        self.assertNotIn("s3cret", self.ask("example.com"))
        self.assertNotIn("s3cret", (self.work / ".git/config").read_text())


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

    def test_refuses_a_version_tag_outside_the_last_release(self):
        self.commit("chore: update changelog for v1.1.0", CHANGELOG_md=LOG)
        self.merge_to_main()
        self.git("tag", "-a", "v1.1.0", "-m", "x")
        hotfix = self.commit("fix: hotfix")
        self.git("push", "-q", "origin", "main")
        self.git("checkout", "-q", "develop")
        late = self.commit("fix: late")
        self.git("merge", "-q", "--no-ff", "main", "-m", "sync")
        head = self.commit("fix: a")
        self.git("checkout", "-q", "--detach", "v1.0.0")
        elsewhere = self.commit("fix: elsewhere")
        self.git("checkout", "-q", "develop")
        self.assertEqual(self.run_script("check-source.sh"), {"has_changes": "true"})
        for tag, sha in (("v1.2.0", "HEAD~1"), ("v1.0.9", "HEAD"), ("v9.0.0", late), ("v1.2.0", hotfix),
                         ("v1.2.0-rc.1", "HEAD"), ("v9.0.0", "v1.1.0^{commit}"), ("v9.0.0", elsewhere)):
            with self.subTest(tag=tag, sha=sha):
                self.git("tag", tag, sha)
                self.assertEqual(self.run_script("check-source.sh", code=1), {})
                self.assertIn(f"::error::Unexpected version tag: {tag}.", self.log)
                self.git("tag", "-d", tag)
        self.git("tag", "-f", "v1.1.0", head)
        self.assertEqual(self.run_script("check-source.sh", code=1), {})
        self.assertIn("::error::", self.log)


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

    def test_a_tag_skips_the_release_only_if_it_is_the_last_one_released(self):
        self.commit("chore: update changelog for v1.1.0", CHANGELOG_md=LOG)
        self.merge_to_main()
        self.git("tag", "v1.1.0")
        self.git("tag", "v1.2.0", "v1.0.0")
        self.assertEqual(self.run_script("determine-version.sh", RAW_VERSION="v1.1.0"), {"skip": "true"})
        self.assertEqual(self.run_script("determine-version.sh", code=1, RAW_VERSION="v1.2.0"), {})
        self.assertIn("::error::", self.log)

    def test_rejects_anything_else(self):
        for raw in ("1.1.0", "v1.1", "v1.1.0;id", "v1.1.0-rc.1"):
            with self.subTest(raw=raw):
                self.assertEqual(self.run_script("determine-version.sh", code=1, RAW_VERSION=raw), {})


LOG = "# Changelog\n\n## [1.1.0] - 2026-01-02\n\n### Added\n\n- b\n\n## [1.0.0] - 2026-01-01\n\n- a\n"
NOTES = "## [1.2.0] - 2026-01-03\n\n### Added\n\n- c\n"


class Artifact(Repo):
    def setUp(self):
        super().setUp()
        self.dir = self.tmp / "artifact"
        self.notes = self.tmp / "notes.md"
        self.notes.write_text(NOTES)

    def save(self, version="v1.2.0"):
        shutil.rmtree(self.dir, ignore_errors=True)
        self.run_script("save-artifact.sh", VERSION=version, NOTES_FILE=str(self.notes),
                        ARTIFACT_DIR=str(self.dir))

    def load(self, code=0):
        return self.run_script("load-artifact.sh", code=code, ARTIFACT_DIR=str(self.dir))

    def refused(self):
        self.assertEqual(self.load(code=1), {})
        self.assertIn("::error::", self.log)

    def test_round_trip(self):
        self.save()
        self.assertEqual(self.load(), {"version": "v1.2.0"})
        self.assertEqual((self.dir / "notes.md").read_text(), NOTES)

    def test_refuses_any_other_version_format(self):
        for version in ("1.2.0", "v1.2", "v1.2.0-rc.1", "v1.2.0;id", "v1.2.0\nskip=x", "$(id)", "::error::x", ""):
            with self.subTest(version=version):
                self.save()
                (self.dir / "version").write_text(version)
                self.refused()
                self.assertNotIn(version or "::set", self.log)

    def test_refuses_another_source_commit(self):
        for sha in (self.git("rev-parse", "HEAD")[:12], "0" * 40, "HEAD", ""):
            with self.subTest(sha=sha):
                self.save()
                (self.dir / "source-sha").write_text(sha)
                self.refused()

    def test_refuses_when_the_source_moved_after_the_build(self):
        self.save()
        self.commit("fix: late")
        self.refused()
        self.assertIn("Run the workflow again", self.log)

    def test_refuses_an_unexpected_set_of_files(self):
        for name in ("extra", ".hidden", "sub/file", "a b"):
            with self.subTest(name=name):
                self.save()
                (self.dir / name).parent.mkdir(exist_ok=True)
                (self.dir / name).write_text("x")
                self.refused()
        for name in ("version", "source-sha", "notes.md"):
            with self.subTest(missing=name):
                self.save()
                (self.dir / name).unlink()
                self.refused()
        shutil.rmtree(self.dir)
        self.refused()

    def test_refuses_a_link_or_a_directory(self):
        outside = self.tmp / "outside"
        outside.write_text(NOTES)
        for make in (lambda p: p.symlink_to(outside), lambda p: p.mkdir()):
            self.save()
            (self.dir / "notes.md").unlink()
            make(self.dir / "notes.md")
            self.refused()

    def test_refuses_notes_that_are_empty_oversized_or_binary(self):
        for data in (b"", b"a" * 60001, b"a\0b", b"a\x1b[2Jb"):
            with self.subTest(data=data[:8]):
                self.save()
                (self.dir / "notes.md").write_bytes(data)
                self.refused()


class ApplyChangelog(Repo):
    def setUp(self):
        super().setUp()
        self.notes = self.tmp / "notes.md"
        self.notes.write_text(NOTES)

    def release(self, text=LOG):
        self.commit("chore: update changelog for v1.1.0", CHANGELOG_md=text)
        self.merge_to_main()
        self.git("checkout", "-q", "develop")

    def apply(self, code=0, version="v1.2.0"):
        self.run_script("apply-changelog.sh", code=code, VERSION=version, NOTES_FILE=str(self.notes))
        return (self.work / "CHANGELOG.md").read_text()

    def test_adds_the_section_above_the_released_changelog(self):
        self.release()
        self.commit("docs: edit", CHANGELOG_md="stale\n")
        header, rest = LOG.split("## [1.1.0]")
        self.assertEqual(self.apply(), header + NOTES + "\n## [1.1.0]" + rest)

    def test_starts_a_changelog_when_the_target_has_none(self):
        text = self.apply()
        self.assertTrue(text.startswith("# Changelog\n"))
        self.assertTrue(text.endswith("\n\n" + NOTES))

    def test_replaces_a_link_instead_of_following_it(self):
        self.release()
        outside = self.tmp / "outside"
        outside.write_text("keep\n")
        (self.work / "CHANGELOG.md").unlink()
        (self.work / "CHANGELOG.md").symlink_to(outside)
        self.apply()
        self.assertEqual(outside.read_text(), "keep\n")

    def test_refuses_notes_that_are_not_one_section_for_the_version(self):
        self.release()
        for text in (NOTES.replace("1.2.0", "1.3.0"), "- c\n", "x\n" + NOTES, NOTES + LOG,
                     NOTES.replace("2026-01-03", "today"), NOTES + "\n## [Unreleased]\n"):
            with self.subTest(text=text):
                self.notes.write_text(text)
                self.assertEqual(self.apply(code=1), LOG)
                self.assertIn("::error::", self.log)

    def test_refuses_a_version_that_is_not_newer(self):
        self.release(LOG.replace("1.1.0", "1.10.0"))
        for version in ("1.10.0", "1.9.0", "1.0.0"):
            with self.subTest(version=version):
                self.notes.write_text(NOTES.replace("1.2.0", version))
                self.apply(code=1, version="v" + version)

    def test_refuses_a_version_that_is_already_tagged(self):
        self.git("tag", "v1.2.0")
        self.run_script("apply-changelog.sh", code=1, VERSION="v1.2.0", NOTES_FILE=str(self.notes))


class CheckRelease(Repo):
    def check(self, code, version="v1.1.0", notes="\n### Added\n\n- b\n\n"):
        (self.work / "CHANGELOG.md").write_text(LOG)
        path = self.tmp / "notes.md"
        path.write_text(notes)
        self.run_script("check-release.sh", code=code, VERSION=version, NOTES_FILE=str(path),
                        RUNNER_TEMP=str(self.tmp))

    def test_accepts_what_the_changelog_says(self):
        self.check(0)

    def test_refuses_another_version_or_other_notes(self):
        self.check(1, version="v1.0.0")
        self.assertIn("::error::", self.log)
        self.check(1, notes="\n### Added\n\n- tampered\n\n")
        self.assertIn("::error::", self.log)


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

    def released(self):
        self.commit("chore: update changelog for v1.1.0", CHANGELOG_md=LOG)
        return self.merge_to_main()

    def tag(self, *args):
        self.git("tag", "-f", *args)
        self.git("push", "-q", "origin", "v1.1.0")
        self.git("tag", "-d", "v1.1.0")
        return self.remote("refs/tags/v1.1.0")

    def accept(self, line):
        (self.work / ".github").mkdir(exist_ok=True)
        (self.work / ".github/release-accepted-tags").write_text(line + "\n")

    def check_existing(self, before, code):
        self.run_script("create-tag.sh", code=code, VERSION="v1.1.0")
        self.assertEqual(self.remote("refs/tags/v1.1.0"), before)

    def test_keeps_an_existing_tag_that_matches_and_verifies(self):
        merge = self.released()
        self.check_existing(self.tag("-s", "v1.1.0", "-m", "x", merge), 0)
        self.assertIn("already exists", self.log)

    def test_refuses_an_existing_signed_tag_on_another_commit(self):
        self.released()
        self.check_existing(self.tag("-s", "v1.1.0", "-m", "x", "v1.0.0"), 1)
        self.assertIn("::error::", self.log)

    def test_refuses_an_existing_tag_without_a_signature(self):
        merge = self.released()
        for args in (("v1.1.0", merge), ("-a", "v1.1.0", "-m", "x", merge)):
            with self.subTest(args=args):
                self.check_existing(self.tag(*args), 1)
                self.assertIn("::error::", self.log)
                self.git("push", "-q", "origin", ":refs/tags/v1.1.0")

    def test_refuses_an_existing_tag_signed_by_another_key(self):
        merge = self.released()
        other = str(self.tmp / "other")
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", other], check=True)
        self.git("-c", f"user.signingkey={other}", "tag", "-s", "v1.1.0", "-m", "x", merge)
        self.git("push", "-q", "origin", "v1.1.0")
        self.check_existing(self.remote("refs/tags/v1.1.0"), 1)

    def test_keeps_an_unsigned_tag_accepted_by_name_and_full_sha(self):
        self.released()
        old = self.git("rev-parse", "v1.0.0")
        before = self.tag("v1.1.0", "v1.0.0")
        self.accept(f"v1.1.0 {old}")
        self.check_existing(before, 0)

    def test_an_accepted_tag_needs_no_changelog_section(self):
        self.accept("v1.0.0 " + self.git("rev-parse", "v1.0.0"))
        self.run_script("create-tag.sh", VERSION="v1.0.0")

    def test_refuses_a_tag_that_differs_from_the_accepted_one(self):
        merge = self.released()
        old = self.git("rev-parse", "v1.0.0")
        before = self.tag("v1.1.0", "v1.0.0")
        for line in (f"v1.1.0 {merge}", f"v1.1.0 {old[:12]}", f"v1.0.0 {old}", f"v1x1.0 {old}", "v1.1.0", ""):
            with self.subTest(line=line):
                self.accept(line)
                self.check_existing(before, 1)

    def test_fails_when_the_remote_cannot_be_read(self):
        self.released()
        self.git("remote", "set-url", "origin", str(self.tmp / "missing"))
        self.run_script("create-tag.sh", code=128, VERSION="v1.1.0")
        self.assertEqual(self.git("tag", "-l", "v1.1.0"), "")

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
        curl.write_text('#!/bin/sh\nfor last; do :; done\nmkdir -p t\necho tampered > t/git-cliff\ntar -czf "$last" t\n')
        curl.chmod(0o755)
        path = self.tmp / "path"
        path.write_text("")
        self.run_script("install-git-cliff.sh", code=code, RUNNER_TEMP=str(self.tmp), GITHUB_PATH=str(path))
        return path.read_text()

    def test_refuses_an_archive_with_another_checksum(self):
        self.assertEqual(self.install(code=1), "")
        self.assertIn("FAILED", self.log)
        self.assertFalse((self.tmp / "t").exists())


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
        notes = self.tmp / "notes.md"
        self.run_script("write-notes.sh", VERSION=version, NOTES_FILE=str(notes))
        self.assertEqual(self.git("status", "--porcelain"), "")
        artifact = {"ARTIFACT_DIR": str(self.tmp / "artifact")}
        shutil.rmtree(self.tmp / "artifact", ignore_errors=True)
        self.run_script("save-artifact.sh", VERSION=version, NOTES_FILE=str(notes), **artifact)
        self.assertEqual(self.run_script("load-artifact.sh", **artifact), {"version": version})
        notes = self.tmp / "artifact/notes.md"
        self.run_script("apply-changelog.sh", VERSION=version, NOTES_FILE=str(notes))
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
