# Compatibility

This page is the only place in the guide that names the current SDK and API versions. Guide pages state minimum versions, such as "since 1.5.0", and link here for the current ones.

The guide is read from `master`, which holds released content only. Each row names the guide ref that documents those versions: the tag `v0.1.0`, then the `master` commit that released the guide. To read the guide that matches the SDK or API version you run, open the repository at that ref, for example `https://github.com/axeptio/headless-cmp-client/tree/117ad2d/docs`.

| Guide ref | iOS SDK | Android SDK | Mobile API      |
| --------- | ------- | ----------- | --------------- |
| `v0.1.0`  | 1.4.1   | 1.4.1       | 0.27.0 / 0.28.0 |
| `117ad2d` | 1.5.0   | 1.5.0       | 0.28.0          |

The last row is the current guide. To check the mobile API version a host runs, call `GET /mobile/changelog`. See [Changelog](./api-reference/changelog.md).

## Bump the guide

Each iOS SDK, Android SDK or mobile API release bumps the guide in the same release train. axeptio-skills is bumped after the guide.

1. Update the guide pages for the new behaviour. State a minimum version where it matters, such as "since 1.5.0". Do not write which version production runs today.
2. Run `scripts/check-doc-versions.sh`. CI runs it on every pull request to `develop` and to `master`.
3. Merge the pull request into `develop`, then open the release pull request from `develop` to `master`.
4. After the release pull request is merged, open a `hotfix/<name>` pull request into `master` that adds a row to the table above, with the release merge commit's short SHA as the guide ref. Use the merge commit on `master`, never a commit on `develop`. The script fails if a ref in the table does not exist.
5. After the hotfix is merged, open a pull request from `master` into `develop` and merge it with a merge commit, so `develop` has the new row.
6. Pin axeptio-skills to the release merge commit (`guide_commit` in its `checks.json`).
