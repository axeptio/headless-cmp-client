# Compatibility

This page is the only place in the guide that names the current SDK and API versions, and the LTS versions of the legacy SDKs. Guide pages state minimum versions, such as "since 1.5.0", and link here for the current ones.

## Guide refs

The guide is read from `master`, which holds released content only. Each row names the guide ref that documents those versions. From `v0.2.0` on, the ref is the release tag `vX.Y.Z`, placed on the release merge commit on `master`. The `117ad2d` row predates this rule and names the `master` commit that released SDK 1.5.0 and API 0.28.0. To read the guide that matches the SDK or API version you run, open the repository at that ref, for example `https://github.com/axeptio/headless-cmp-client/tree/v0.1.0/docs`.

| Guide ref | iOS SDK | Android SDK | Mobile API      |
| --------- | ------- | ----------- | --------------- |
| `v0.1.0`  | 1.4.1   | 1.4.1       | 0.27.0 / 0.28.0 |
| `117ad2d` | 1.5.0   | 1.5.0       | 0.28.0          |
| `v0.2.0`  | 1.5.0   | 1.5.0       | 0.28.0          |

The last row is the latest tagged guide. A new SDK or API version appears under [Current versions](#current-versions) first, and gets its row here once its guide tag exists.

## Current versions

| Component   | Current version |
| ----------- | --------------- |
| iOS SDK     | 1.6.0           |
| Android SDK | 1.6.0           |
| Mobile API  | 0.29.0          |

To check the mobile API version a host runs, call `GET /mobile/changelog`. See [Changelog](./api-reference/changelog.md).

## Minimum Android version

| Android SDK       | Minimum Android version |
| ----------------- | ----------------------- |
| 1.7.0 or later    | Android 8.0 (API 26)    |
| 1.6.0 and earlier | Android 13 (API 33)     |

Some permission types are not available on older Android versions. See [Permission types by Android version](./guides/native-android.md#permission-types-by-android-version).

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

1. Update the guide pages for the new behaviour. State a minimum version where it matters, such as "since 1.5.0". Do not write which version production runs today. Update the [Current versions](#current-versions) table on this page.
2. Run `scripts/check-doc-versions.sh`. CI runs it on every pull request to `develop` and to `master`.
3. Merge the pull request into `develop`, then open the release pull request from `develop` to `master`.
4. After the release pull request is merged, create the tag `vX.Y.Z` on its merge commit on `master`, never on a commit on `develop`. Then open a `hotfix/<name>` pull request into `master` that adds a row to the [guide-ref table](#guide-refs) of this page, with that tag as the guide ref. Add the row only once the tag exists: the script fails if a ref in the table does not exist.
5. After the hotfix is merged, open a pull request from `master` into `develop` and merge it with a merge commit, so `develop` has the new row.
6. Pin axeptio-skills to the release tag (`guide_ref` in its `checks.json`).
