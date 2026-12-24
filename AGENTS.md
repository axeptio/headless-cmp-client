# Agent Instructions

## Branch and release flow

- `develop` is the integration branch. Every work pull request targets `develop`.
- `master` holds the published guide: readers and axeptio-skills read it. It changes only through a release pull request from `release/YYYY-MM-DD`, merged with a merge commit. The `Master source guard` check accepts `release/YYYY-MM-DD`, `develop` and `hotfix/<name>` from this repository, and fails any other source.
- `create-release-pr.yml` opens the release pull request every Monday, or by hand, with the changelog and the version bump. `auto-release.yml` then creates the tag, the GitHub Release and the sync-back pull request. Do not edit `CHANGELOG.md`, bump the version or create a tag by hand. See [Release automation](docs/compatibility.md#release-automation).
- After any merge into `master`, merge the sync-back pull request into `develop` with a merge commit. The next release run fails while `develop` is behind `master`.
- `master` stays the default branch, so `blob/master` links show released content only.
- After a release, the guide ref in `docs/compatibility.md` is the release tag `vX.Y.Z`, placed on the release pull request's merge commit on `master`. See [Bump the guide](docs/compatibility.md#bump-the-guide).

## Non-Interactive Shell Commands

**ALWAYS use non-interactive flags** with file operations to avoid hanging on confirmation prompts.

Shell commands like `cp`, `mv`, and `rm` may be aliased to include `-i` (interactive) mode on some systems, causing the agent to hang indefinitely waiting for y/n input.

**Use these forms instead:**
```bash
# Force overwrite without prompting
cp -f source dest           # NOT: cp source dest
mv -f source dest           # NOT: mv source dest
rm -f file                  # NOT: rm file

# For recursive operations
rm -rf directory            # NOT: rm -r directory
cp -rf source dest          # NOT: cp -r source dest
```

**Other commands that may prompt:**
- `scp` - use `-o BatchMode=yes` for non-interactive
- `ssh` - use `-o BatchMode=yes` to fail instead of prompting
- `apt-get` - use `-y` flag
- `brew` - use `HOMEBREW_NO_AUTO_UPDATE=1` env var
