import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

from test_release import Repo


@unittest.skipUnless(shutil.which("gpg") or os.environ.get("CI"), "gpg is not installed")
class ImportKey(Repo):
    @classmethod
    def setUpClass(cls):
        holder = tempfile.TemporaryDirectory(dir="/tmp")
        cls.addClassCleanup(holder.cleanup)
        home = {**os.environ, "GNUPGHOME": holder.name}
        cls.addClassCleanup(subprocess.run, ["gpgconf", "--kill", "gpg-agent"], env=home)
        cls.keys = {}
        for email in ("bot@example.com", "other@example.com"):
            gpg = ["gpg", "--batch", "--quiet", "--pinentry-mode", "loopback", "--passphrase", ""]
            subprocess.run([*gpg, "--quick-gen-key", f"axeptio-bot <{email}>", "ed25519", "sign", "never"],
                           env=home, check=True, capture_output=True)
            cls.keys[email] = subprocess.run([*gpg, "--armor", "--export-secret-keys", email], env=home,
                                             check=True, capture_output=True, text=True).stdout

    def setUp(self):
        super().setUp()
        base = tempfile.TemporaryDirectory(dir="/tmp")
        self.addCleanup(base.cleanup)
        self.home = pathlib.Path(base.name, "gnupg")
        self.env["GNUPGHOME"] = str(self.home)
        self.addCleanup(subprocess.run, ["gpgconf", "--kill", "gpg-agent"], env=self.env, capture_output=True)

    def load(self, key, code=0, email="bot@example.com"):
        self.run_script("import-key.sh", code=code, GPG_PRIVATE_KEY=key, BOT_EMAIL=email)

    def test_signs_commits_and_tags_as_the_bot(self):
        self.load(self.keys["bot@example.com"])
        self.commit("chore: update changelog for v1.1.0", CHANGELOG_md="## [1.1.0]\n")
        self.assertEqual(self.git("log", "-1", "--format=%an <%ae> %cn <%ce>"),
                         "axeptio-bot <bot@example.com> axeptio-bot <bot@example.com>")
        self.git("verify-commit", "HEAD")
        self.merge_to_main()
        self.run_script("create-tag.sh", VERSION="v1.1.0")
        self.git("verify-tag", "v1.1.0")
        self.run_script("create-tag.sh", VERSION="v1.1.0")
        self.assertIn("already exists", self.log)

    def test_keeps_the_key_out_of_the_log_and_the_workspace(self):
        key = self.keys["bot@example.com"]
        self.load(key)
        self.assertEqual(self.home.stat().st_mode & 0o777, 0o700)
        secret = key.splitlines()[3]
        self.assertNotIn(secret, self.log)
        self.assertNotIn("PRIVATE KEY", self.log)
        for path in self.work.rglob("*"):
            if path.is_file():
                self.assertNotIn(secret.encode(), path.read_bytes(), path)

    def test_fails_closed(self):
        good = self.keys["bot@example.com"]
        for name, key, email in (("no key", "", "bot@example.com"), ("no email", good, ""),
                                 ("not a key", "s3cret-material", "bot@example.com"),
                                 ("wrong email", good, "other@example.com"),
                                 ("part of the email", good, "example.com"),
                                 ("two keys", good + self.keys["other@example.com"], "bot@example.com")):
            with self.subTest(name=name):
                shutil.rmtree(self.home, ignore_errors=True)
                self.load(key, 1, email)
                self.assertIn("::error::", self.log)
                self.assertNotIn("s3cret-material", self.log)
                self.assertNotIn("commit.gpgsign=true", self.git("config", "--local", "--list"))

    def test_refuses_a_keyring_that_already_exists(self):
        self.home.mkdir()
        self.load(self.keys["bot@example.com"], 1)

    def test_removes_the_key(self):
        self.run_script("remove-key.sh")
        self.load(self.keys["bot@example.com"])
        self.run_script("remove-key.sh")
        self.assertFalse(self.home.exists())

    def test_removes_the_key_when_the_agent_cannot_be_stopped(self):
        self.load(self.keys["bot@example.com"])
        fake = self.tmp / "bin/gpgconf"
        fake.write_text("#!/bin/sh\nexit 1\n")
        fake.chmod(0o755)
        self.run_script("remove-key.sh", code=1)
        fake.unlink()
        self.assertFalse(self.home.exists())


if __name__ == "__main__":
    unittest.main()
