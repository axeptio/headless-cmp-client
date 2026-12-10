# Agent Instructions

## Branch and release flow

- `develop` is the integration branch. Every work pull request targets `develop`.
- `master` holds the published guide: readers and axeptio-skills read it. It changes only through a release pull request from `develop`, merged with a merge commit. The `Master source guard` check fails a pull request into `master` from any other branch, except `hotfix/<name>`.
- After a hotfix into `master`, merge `master` back into `develop` with a pull request (merge commit).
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
