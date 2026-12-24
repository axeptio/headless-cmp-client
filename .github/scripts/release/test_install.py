import re
import shutil
import unittest

from test_release import ROOT, Repo

ACCEPTED = "v0.2.0 cc0ec80c5135bdaeba14a9d456b5a037f57c22a4\n"


class Install(Repo):
    def setUp(self):
        super().setUp()
        self.released = self.git("rev-parse", "HEAD")
        self.git("tag", "v0.2.0", self.released)
        self.git("push", "-q", "origin", "v0.2.0")
        shutil.copy(ROOT / "CHANGELOG.md", self.work)
        (self.work / ".github").mkdir()
        self.notes = self.tmp / "notes.md"

    def accept(self, sha):
        (self.work / ".github/release-accepted-tags").write_text(f"v0.2.0 {sha}\n")
        self.commit("ci: add the release automation")
        self.merge_to_main()

    def test_the_unsigned_v0_2_0_tag_is_kept_and_gets_its_release(self):
        self.accept(self.released)
        self.assertEqual(self.run_script("resolve-version.sh", NOTES_FILE=str(self.notes)), {"version": "v0.2.0"})
        self.run_script("create-tag.sh", VERSION="v0.2.0")
        self.run_script("publish-release.sh", VERSION="v0.2.0", NOTES_FILE=str(self.notes))
        self.run_script("sync-back.sh", VERSION="v0.2.0")
        self.assertEqual(self.remote("refs/tags/v0.2.0"), self.released)
        self.assertEqual(len(self.calls("release", "create")), 1)
        self.assertEqual(len(self.calls("pr", "create")), 1)

    def test_a_moved_v0_2_0_tag_is_refused(self):
        self.accept("0" * 40)
        self.run_script("create-tag.sh", code=1, VERSION="v0.2.0")


class AcceptedTags(unittest.TestCase):
    def test_only_the_v0_2_0_tag_is_accepted(self):
        self.assertEqual((ROOT / ".github/release-accepted-tags").read_text(), ACCEPTED)

    def test_the_changelog_starts_at_or_after_v0_2_0(self):
        versions = re.findall(r"^## \[(.+?)\]", (ROOT / "CHANGELOG.md").read_text(), re.M)
        self.assertEqual(versions[-1], "0.2.0")


if __name__ == "__main__":
    unittest.main()
