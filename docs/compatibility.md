# Compatibility

This page is the only place in the guide that names the current SDK and API versions, and the LTS versions of the legacy SDKs. Guide pages state minimum versions, such as "since 1.5.0", and link here for the current ones.

The guide is read from `master`, which holds released content only. Each row names the guide ref that documents those versions. From `v0.2.0` on, the ref is the release tag `vX.Y.Z`, placed on the release merge commit on `master`. The `117ad2d` row predates this rule and names the `master` commit that released SDK 1.5.0 and API 0.28.0. To read the guide that matches the SDK or API version you run, open the repository at that ref, for example `https://github.com/axeptio/headless-cmp-client/tree/v0.1.0/docs`.

| Guide ref | iOS SDK | Android SDK | Mobile API      |
| --------- | ------- | ----------- | --------------- |
| `v0.1.0`  | 1.4.1   | 1.4.1       | 0.27.0 / 0.28.0 |
| `117ad2d` | 1.5.0   | 1.5.0       | 0.28.0          |
| `v0.2.0`  | 1.5.0   | 1.5.0       | 0.28.0          |

The last row is the current guide. To check the mobile API version a host runs, call `GET /mobile/changelog`. See [Changelog](./api-reference/changelog.md).

## Legacy SDKs

The legacy SDKs came before the native SDKs and the headless API. Each one has an LTS version: its last version. Every older version is deprecated. See [Legacy SDKs](./guides/legacy-sdks.md) for what each status means and where to move.

| SDK                                               | LTS version | Deprecated                      |
| ------------------------------------------------- | ----------- | ------------------------------- |
| Legacy iOS SDK `AxeptioIOSSDK`                    | 2.5.2       | older than 2.5.2                |
| Legacy Android SDK `io.axept.android:android-sdk` | 2.7.0       | older than 2.7.0                |
| Flutter SDK `axeptio_sdk`                         | 3.1.1       | older than 3.1.1 (2.x included) |
| React Native SDK `@axeptio/react-native-sdk`      | 2.4.0       | older than 2.4.0                |

## Bump the guide

Each iOS SDK, Android SDK or mobile API release bumps the guide in the same release train. axeptio-skills is bumped after the guide.

1. Update the guide pages for the new behaviour. State a minimum version where it matters, such as "since 1.5.0". Do not write which version production runs today.
2. Run `scripts/check-doc-versions.sh`. CI runs it on every pull request to `develop` and to `master`.
3. Merge the pull request into `develop`.
4. Review and merge the release pull request, `chore(release): vX.Y.Z`. See [Release automation](#release-automation).
5. Check that the tag `vX.Y.Z` is on the release merge commit on `master`. Then open a `hotfix/<name>` pull request into `master` that adds a row to the guide-ref table at the top of this page, with that tag as the guide ref. Add the row only once the tag exists: the script fails if a ref in the table does not exist. Name the commit `docs(compatibility): add the vX.Y.Z row`: the changelog skips that subject, so the row does not start another release.
6. Merge the sync-back pull request, `chore: sync master into develop after vX.Y.Z`, so `develop` has the tag and the new row.
7. Pin axeptio-skills to the release tag (`guide_ref` in its `checks.json`).

## Release automation

Two workflows prepare and publish each release. A person reviews and merges every pull request.

| Workflow                | Runs                                                 | Does                                                                                                    |
| ----------------------- | ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `create-release-pr.yml` | Every Monday at 08:00 UTC, or by hand from `master`  | Opens a pull request from `release/YYYY-MM-DD` into `master`, with the changelog and the version bump   |
| `auto-release.yml`      | On every push to `master`, or by hand from `master`  | Creates the signed tag and the GitHub Release, then opens the sync-back pull request into `develop`     |

- **Merge method:** merge the release and sync-back pull requests with a merge commit. A squash or a rebase breaks the history that the next release reads.
- **Version:** it comes from the commits since the last tag. A `feat` bumps the minor version, a breaking change the major version, and the other listed types the patch version. `ci`, `test` and `style` commits alone do not start a release.
- **Late fix:** merge it into `develop`, then run `create-release-pr.yml` again on the same day. The open pull request is updated. On another day, a new pull request opens and the run names the older one: close it.
- **`develop` is behind `master`:** the run fails. Merge the sync-back pull request, then run it again.
- **The last release has no tag:** the run fails. Run `auto-release.yml` by hand, then run it again.
- **`develop` moves during the run:** the run fails, because the release would not match the notes. Run it again.
- **The tag already exists:** the run continues only if the tag is on the release commit and has the bot's signature. Otherwise it fails and publishes nothing. `.github/release-accepted-tags` lists the only exception, `v0.2.0`, by its full commit SHA.
- **A version tag that no release created:** `create-release-pr.yml` fails, because the tag would change the next version or hide changes from the changelog. Find out who created it, then delete it.
- **Turn it off:** delete `.github/release-automation-enabled` on `master`. Both workflows then do nothing.

Each workflow has three jobs, so the code that prepares a release never runs next to a secret.

| Job       | Secrets                        | Does                                                                               |
| --------- | ------------------------------ | ---------------------------------------------------------------------------------- |
| `gate`    | None                           | Checks that `.github/release-automation-enabled` exists                            |
| `build`   | None                           | Computes the version and the notes, and uploads them as the `release` artifact     |
| `publish` | From the `release` environment | Validates the artifact, then signs, pushes and calls GitHub with a one-hour token  |

The `release` environment accepts runs from `master` only. An administrator sets these values in it, and nowhere else:

| Name                      | Kind     | Value                                                                                  |
| ------------------------- | -------- | -------------------------------------------------------------------------------------- |
| `RELEASE_APP_CLIENT_ID`   | Variable | Client ID of the GitHub App, installed with contents and pull requests write access    |
| `RELEASE_APP_PRIVATE_KEY` | Secret   | Private key of the GitHub App                                                          |
| `RELEASE_GPG_PRIVATE_KEY` | Secret   | The bot's signing key, without a passphrase. Its only email is `RELEASE_BOT_EMAIL`     |
| `RELEASE_BOT_EMAIL`       | Variable | Email of the bot                                                                       |

One more value is a repository variable, because the pull request title check runs outside the environment: `RELEASE_APP_BOT_LOGIN`, the login of the GitHub App, `<app-name>[bot]`. With it, the release and sync-back pull requests of the App need no ticket ID. Without it, the title check fails on them.
