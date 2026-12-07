# Compatibility

This page is the only place in the guide that names the current SDK and API versions. Guide pages state minimum versions, such as "since 1.5.0", and link here for the current ones.

The guide is read from `master`. Each guide release is tagged `vX.Y.Z`, so you can open the guide that matches the SDK or API version you run.

| Guide  | iOS SDK | Android SDK | Mobile API      |
| ------ | ------- | ----------- | --------------- |
| v0.1.0 | 1.4.1   | 1.4.1       | 0.27.0 / 0.28.0 |
| v0.2.0 | 1.5.0   | 1.5.0       | 0.28.0          |

The last row is the current guide. To check the mobile API version a host runs, call `GET /mobile/changelog`. See [Changelog](./api-reference/changelog.md).

## Bump the guide

Each iOS SDK, Android SDK or mobile API release bumps the guide in the same release train. axeptio-skills is bumped after the guide.

1. Update the guide pages for the new behaviour. State a minimum version where it matters, such as "since 1.5.0". Do not write which version production runs today.
2. Add a row to the table above for the new guide version.
3. Bump `version` in `package.json` to the same guide version.
4. Run `scripts/check-doc-versions.sh`. CI runs it on every pull request to `master`.
5. After the pull request is merged, tag the merge commit `vX.Y.Z`.
6. Update axeptio-skills to the new guide tag.
