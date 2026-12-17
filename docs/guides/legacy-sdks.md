# Legacy SDKs

This page gives the status of the Axeptio SDKs that came before the native SDKs and the headless API, and where to move from each one. The LTS version of each legacy SDK, and the current versions of the native SDKs and of the API, are in [Compatibility](../compatibility.md).

## Status

| SDK                                               | Relies on                                                             | Status                                                                                      | Move to                                                                                                        |
| ------------------------------------------------- | --------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| React Native SDK 2.x                              | The legacy SDKs `io.axept.android:android-sdk` and `AxeptioIOSSDK`    | LTS at the version in [Compatibility](../compatibility.md#legacy-sdks), deprecated below it | The headless API: [React Native guide](./react-native.md)                                                      |
| Flutter SDK 2.x                                   | The legacy SDKs `io.axept.android:android-sdk` and `AxeptioIOSSDK`    | Deprecated                                                                                  | Flutter SDK 3.x at its LTS version, or the headless API: [Flutter](./headless-other.md#flutter)                |
| Flutter SDK 3.x                                   | Neither legacy SDK. It shows the consent screens in a Flutter WebView | LTS at the version in [Compatibility](../compatibility.md#legacy-sdks), deprecated below it | The headless API: [Flutter](./headless-other.md#flutter)                                                       |
| Legacy Android SDK `io.axept.android:android-sdk` | Nothing                                                               | LTS at the version in [Compatibility](../compatibility.md#legacy-sdks), deprecated below it | The [native Android SDK](./native-android.md). See [From the legacy native SDKs](#from-the-legacy-native-sdks) |
| Legacy iOS SDK `AxeptioIOSSDK`                    | Nothing                                                               | LTS at the version in [Compatibility](../compatibility.md#legacy-sdks), deprecated below it | The [native iOS SDK](./native-ios.md). See [From the legacy native SDKs](#from-the-legacy-native-sdks)         |

The native Android and iOS SDKs have no React Native or Flutter wrapper.

## What LTS means

The LTS version is the last version of a legacy SDK. It works and stays installable. Known bugs are not always fixed and it gets no new features. Use it only until you move to the native SDK or the headless API.

## What deprecated means

A deprecated version is any version older than the LTS version. It still runs. It gets no fixes and no new features. No sunset date is published, so nobody can say how long it will keep working. Upgrade at least to the LTS version now; moving to the native SDK or the headless API is the target.

## Install the legacy iOS SDK

Install the legacy iOS SDK `AxeptioIOSSDK` with Swift Package Manager only. CocoaPods trunk stops at 2.5.1, which is deprecated: the LTS version is not published there.

To install the LTS version:

1. Remove `pod 'AxeptioIOSSDK'` from your Podfile and run `pod install`.
2. In Xcode, add the Swift package `https://github.com/axeptio/axeptio-ios-sdk.git`. Set the rule to Exact Version, at the LTS version given in [Compatibility](../compatibility.md#legacy-sdks).

CocoaPods and Swift Package Manager can coexist in the same project: other pods stay in your Podfile.

## Migrate

### From React Native SDK 2.x

Call the headless API from your app, and draw the consent screens yourself. The [React Native guide](./react-native.md) walks through an example app with the same steps.

### From Flutter SDK 2.x

Two paths:

- Upgrade to Flutter SDK 3.x, at its LTS version. It needs no native SDK and no Maven or CocoaPods credentials. See the [Flutter SDK README](https://github.com/axeptio/flutter-sdk#readme).
- Call the headless API and draw the screens yourself. See [Flutter](./headless-other.md#flutter).

### From the legacy native SDKs

Moving to the native SDKs is a new integration, not a version bump. The native SDKs are separate products, with other artifacts and another API. Do not include a legacy SDK and a native SDK in the same app.

Each native SDK README maps the legacy calls to the new ones:

- Android: [Migrating from the WebView SDK](https://github.com/axeptio/native-android-sdk#migrating-from-the-webview-sdk)
- iOS: [Migrating from the WebView SDK](https://github.com/axeptio/native-ios-sdk#migrating-from-the-webview-sdk)

In the native Android SDK, `token` is your project's API token. It no longer transfers an existing consent.

Then follow the [Android guide](./native-android.md) or the [iOS guide](./native-ios.md).

---

**Related**: [Compatibility](../compatibility.md) | [Other platforms](./headless-other.md) | [React Native guide](./react-native.md) | [Get notified of updates](../api-reference/changelog.md#get-notified-of-updates)
