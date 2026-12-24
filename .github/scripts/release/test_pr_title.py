import json
import pathlib
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[3]
WORKFLOW = ROOT / ".github/workflows/validate-pull-request-title.yml"
REPO = "axeptio/headless-cmp-client"
APP = "axeptio-release[bot]"
RELEASE = ("release/2026-12-28", "master", "chore(release): v0.3.0")
SYNC = ("sync/master-to-develop-2026-12-28", "develop", "chore: sync master into develop after v0.3.0")

RUN = r"""
const { env, script, pr } = JSON.parse(require('fs').readFileSync(0, 'utf8'));
Object.assign(process.env, env);
const log = [];
const core = { info() {}, warning() {}, setOutput() {}, setFailed: (m) => log.push(['failed', m]) };
const [owner, repo] = 'axeptio/headless-cmp-client'.split('/');
const context = { repo: { owner, repo }, payload: { pull_request: pr } };
const github = { rest: { pulls: {
  get: async () => ({ data: pr }),
  update: async (a) => log.push(['renamed', a.title]),
} } };
const F = Object.getPrototypeOf(async function () {}).constructor;
new F('github', 'context', 'core', script)(github, context, core).then(() => console.log(JSON.stringify(log)));
"""


def ticket_step():
    steps = json.loads(subprocess.run(
        ["ruby", "-ryaml", "-rjson", "-e", "puts YAML.load_file(ARGV[0])['jobs']['validate']['steps'].to_json",
         str(WORKFLOW)], capture_output=True, text=True, check=True).stdout)
    return next(s for s in steps if s.get("id") == "ticket")


class TicketCheck(unittest.TestCase):
    step = ticket_step()

    def check(self, author, pull, repo=REPO, login=APP, kind="Bot", body="- a fix [MSK-572]"):
        head, base, title = pull
        env = {k: v for k, v in self.step["env"].items() if "${{" not in v}
        env["RELEASE_BOT_LOGIN"] = login
        pr = {"number": 1, "title": title, "body": body, "user": {"login": author, "type": kind},
              "head": {"ref": head, "repo": repo and {"full_name": repo}}, "base": {"ref": base}}
        r = subprocess.run(["node", "-e", RUN], capture_output=True, text=True,
                           input=json.dumps({"env": env, "script": self.step["with"]["script"], "pr": pr}))
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def test_the_login_comes_from_the_repository_variable(self):
        self.assertEqual(self.step["env"].get("RELEASE_BOT_LOGIN"), "${{ vars.RELEASE_APP_BOT_LOGIN }}")

    def test_the_release_app_needs_no_ticket_on_its_own_branches(self):
        for pull in (RELEASE, SYNC):
            for body in ("- a fix [MSK-572]", ""):
                with self.subTest(pull=pull, body=body):
                    self.assertEqual(self.check(APP, pull, body=body), [])

    def test_everyone_else_needs_a_ticket(self):
        for author in ("axeptio-bot", "dependabot[bot]", "axeptio-release", "xaxeptio-release[bot]", "someone"):
            for pull in (RELEASE, SYNC):
                with self.subTest(author=author, pull=pull):
                    self.assertEqual([k for k, _ in self.check(author, pull, body="")], ["failed"])

    def test_the_app_is_not_exempt_on_a_fork(self):
        for repo in ("someone/headless-cmp-client", None):
            with self.subTest(repo=repo):
                self.assertEqual([k for k, _ in self.check(APP, RELEASE, repo=repo, body="")], ["failed"])

    def test_the_app_is_not_exempt_on_another_branch_or_base(self):
        title = "chore: x"
        for pull in (("feature/x", "develop", title), ("release/x", "master", title),
                     ("release/2026-12-28-x", "master", title), ("x/release/2026-12-28", "master", title),
                     ("release/2026-12-28", "develop", title), ("sync/master-to-develop-x", "develop", title),
                     ("sync/master-to-develop-2026-12-28", "master", title)):
            with self.subTest(pull=pull):
                self.assertEqual([k for k, _ in self.check(APP, pull, body="")], ["failed"])

    def test_nobody_is_exempt_when_the_login_is_missing_or_not_a_bot(self):
        for login, author, kind in (("", "", "User"), ("", APP, "Bot"), ("someone", "someone", "User"),
                                    (APP, APP, "User")):
            with self.subTest(login=login, author=author, kind=kind):
                self.assertEqual([k for k, _ in self.check(author, RELEASE, login=login, kind=kind, body="")],
                                 ["failed"])


if __name__ == "__main__":
    unittest.main()
