# Q&A

Short answers to the questions customers ask most about the Axeptio SDKs and the headless API. Each answer links the guide section that holds the detail.

## General

### Can we use a specific configuration version?

You can pin a configuration, not a past version of it.

- **A configuration:** yes. Pin its `configId`: `configId = "…"` on Android, `.configId("…")` on iOS, or the `{configId}` path segment with the headless API. See [Identifiers: configId](./getting-started/identifiers.md#configid).
- **A past published revision:** no. The API serves only the latest published configuration. The `?version=` query parameter is your app version, not a configuration version. See [Configuration versions](./getting-started/identifiers.md#configuration-versions).

## Headless API

### How do we set up a project?

1. In the back office, create the project and a **published** cookie configuration.
2. Request the bearer token from **Axeptio Customer Success**, the only route that issues tokens. Give the project ID, and ask for one token per environment: staging and production.
3. Share this documentation and the Swagger UI (`/mobile/docs` on each host) with the developers. They test on staging before going live.

See [Credentials: how to get them](./getting-started/credentials.md#how-to-get-them) and [Onboarding](./getting-started/onboarding.md).

### Are there technical updates?

Yes, the SDKs and the API ship new versions. The versions this guide documents are in [Compatibility](./compatibility.md). The API changes are in `GET /mobile/changelog`: see [API changelog](./api-reference/changelog.md).

### Do we need GitHub alerts to be notified of updates?

No, they are optional, and useful for the native SDKs only. On the SDK repository, click **Watch**, then **Custom**, and tick **Releases**. A headless integration polls `GET /mobile/changelog` about once a day and logs `Deprecation` and `Sunset` response headers.

See [Get notified of updates](./api-reference/changelog.md#get-notified-of-updates).

## Native SDKs

### Should we create one configuration per OS?

No. Do not pin a `configId`: let the API pick the configuration by location and language.

- Android: `targetService = AxeptioService.Brands`, with no `configId`.
- iOS: `.flowType(.brands)`.
- Headless: `GET /mobile/geolocation/{projectId}?language=<device language>`, then use `resolvedConfig.configId`.

In the back office, create one configuration per region and language, and set a geolocation fallback configuration. See [Several regions or languages](./getting-started/onboarding.md#several-regions-or-languages).

The API cannot pick a configuration per OS. iOS and Android share each configuration, so it must list every vendor used on either platform. A vendor missing from the configuration has no consent: treat it as refused. When `askNewConsent` is on, adding a vendor later asks every user again, on both platforms. See [iOS and Android apps](./getting-started/onboarding.md#ios-and-android-apps) and [When to ask again](./getting-started/consent-workflow.md#when-to-ask-again).

Separate configurations per OS are possible only if each app pins its own `configId`. You then lose the selection by location and language.

### Is the look of the screens set in the back office?

Yes, and only there: colours, texts, images and layout. The SDKs have no theme setting in code. See [Labels, images and layout](./ui/screens.md#labels-images-and-layout).

### Where is the documentation?

- [Android guide](./guides/native-android.md) and [iOS guide](./guides/native-ios.md).
- SDK READMEs: [Android](https://github.com/axeptio/native-android-sdk) and [iOS](https://github.com/axeptio/native-ios-sdk).

The minimum OS versions are in the Requirements section of each guide: [Android](./guides/native-android.md#requirements), [iOS](./guides/native-ios.md#requirements).

### Do apps on the old native SDKs need to migrate?

Yes. The last version of the legacy SDKs `io.axept.android:android-sdk` and `AxeptioIOSSDK` is LTS (see [Compatibility](./compatibility.md#legacy-sdks)) and every older version is deprecated. Moving to the native SDKs is a new integration, not a version bump: other artifacts and another API. Each SDK README maps the old calls to the new ones. See [From the legacy native SDKs](./guides/legacy-sdks.md#from-the-legacy-native-sdks).

### Can we install the legacy iOS SDK with CocoaPods?

Not at the LTS version. CocoaPods trunk stops at 2.5.1, which is deprecated. Remove `pod 'AxeptioIOSSDK'` from your Podfile and add the Swift package `https://github.com/axeptio/axeptio-ios-sdk.git` with the rule Exact Version, at the LTS version given in [Compatibility](./compatibility.md#legacy-sdks). CocoaPods and Swift Package Manager can coexist in the same project. See [Install the legacy iOS SDK](./guides/legacy-sdks.md#install-the-legacy-ios-sdk).

## React Native and Flutter

### What do we do for apps built with Flutter or React Native?

Move them to the headless API: see [Other platforms](./guides/headless-other.md), its [Flutter](./guides/headless-other.md#flutter) section, and the [React Native guide](./guides/react-native.md). Flutter apps can also stay on Flutter SDK 3.x at its LTS version for now.

### Are these SDKs still maintained?

- **React Native SDK:** LTS at its last version, deprecated below it. It relies on the legacy native SDKs.
- **Flutter SDK 3.x:** LTS at its last version, deprecated below it. It relies on neither legacy SDK: it shows the consent screens in a Flutter WebView.
- **Flutter SDK 2.x:** deprecated. It relies on the legacy native SDKs.

The LTS versions are in [Compatibility](./compatibility.md#legacy-sdks).

The native SDKs have no React Native or Flutter wrapper. See [Legacy SDKs](./guides/legacy-sdks.md#status).

### Is a migration required?

Yes for every deprecated version: upgrade at least to the LTS version now. Flutter SDK 2.x can move to Flutter SDK 3.x at its LTS version. Flutter SDK 3.x and React Native SDK at the LTS version can stay for now; the target is the headless API. See [Migrate](./guides/legacy-sdks.md#migrate).

### Can we keep a deprecated version as it is?

It still runs, but it gets no fixes and no new features. No sunset date is published, so nobody can say how long it will keep working. Upgrade at least to the LTS version now, and plan the move to the native SDK or the headless API. See [What deprecated means](./guides/legacy-sdks.md#what-deprecated-means).

### Will Axeptio build React Native or Flutter SDKs again?

This is a product decision, owned by Axeptio Product management. It is still open, and nothing is promised. Today, the path for these platforms is the headless API: see [Other platforms](./guides/headless-other.md).

---

**Related**: [Onboarding](./getting-started/onboarding.md) | [Compatibility](./compatibility.md) | [Legacy SDKs](./guides/legacy-sdks.md) | [API changelog](./api-reference/changelog.md)
