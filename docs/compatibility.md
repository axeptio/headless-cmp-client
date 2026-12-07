# Compatibility

This page is the only place in the guide that names the current SDK and API versions. Guide pages state minimum versions, such as "since 1.5.0", and link here for the current ones.

The guide is read from `master`. Each row names the guide ref that documents those versions: the tag `v0.1.0`, then the `master` commit that updated the guide. To read the guide that matches the SDK or API version you run, open the repository at that ref, for example `https://github.com/axeptio/headless-cmp-client/tree/117ad2d/docs`.

| Guide ref | iOS SDK | Android SDK | Mobile API      |
| --------- | ------- | ----------- | --------------- |
| `v0.1.0`  | 1.4.1   | 1.4.1       | 0.27.0 / 0.28.0 |
| `117ad2d` | 1.5.0   | 1.5.0       | 0.28.0          |

The last row is the current guide. To check the mobile API version a host runs, call `GET /mobile/changelog`. See [Changelog](./api-reference/changelog.md).

## Bump the guide

Each iOS SDK, Android SDK or mobile API release bumps the guide in the same release train. axeptio-skills is bumped after the guide.

1. Update the guide pages for the new behaviour. State a minimum version where it matters, such as "since 1.5.0". Do not write which version production runs today.
2. Run `scripts/check-doc-versions.sh`. CI runs it on every pull request to `master`.
3. After the pull request is merged, add a row to the table above with the merge commit's short SHA as the guide ref. The script fails if a ref in the table does not exist.
4. Pin axeptio-skills to that commit (`guide_commit` in its `checks.json`).
