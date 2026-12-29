# iOS app with the Axeptio Swift SDK

Use this guide when your iOS app uses the Axeptio Swift native SDK. The SDK shows the consent screens and syncs the user's choices with the Axeptio headless API.

The headless API is a requirement of the SDK. Your app needs a bearer token and a project. The SDK calls the API for you.

If you want to draw your own screens and call the API yourself, see [Native app with its own UI](./headless-native-app.md).

## Versions

This guide covers:

| Component  | Version                                                                                                           |
| ---------- | ----------------------------------------------------------------------------------------------------------------- |
| iOS SDK    | 1.5.0 or later. Current version: see [Compatibility](../compatibility.md). Events marked "since 1.5.0" need 1.5.0 |
| Mobile API | 0.28.0 or later. Current version: see [Compatibility](../compatibility.md)                                        |

## Requirements

- An Axeptio project set up for mobile in the back-office. See [Onboarding](../getting-started/onboarding.md).
- A bearer token for the project. See [Credentials](../getting-started/credentials.md).
- A project ID, and a configuration ID (`configId`) if you pin one. See [Identifiers](../getting-started/identifiers.md).
- iOS 17.0 or later, Xcode 16 or later, and Swift 5.9 or later.
- A staging host for testing, selected with `environment: .staging`. Use production for live data.
- `NSUserTrackingUsageDescription` in `Info.plist`: the consent flow requests App Tracking Transparency when the system has no recorded answer yet, so the key is required. See [ATT and analytics](#att-and-analytics).

Keep the bearer token out of source control. Load it from your build configuration or your server.

## Install

Add the Swift package in Xcode:

1. Choose **File > Add Package Dependencies...**
2. Enter `https://github.com/axeptio/native-ios-sdk.git`.
3. Choose the **Up to Next Major Version** rule. Use the latest release listed on the [releases page](https://github.com/axeptio/native-ios-sdk/releases).
4. Add the **AxeptioSDK** product to your app target.

Or add it to a `Package.swift` manifest:

```swift
dependencies: [
    .package(url: "https://github.com/axeptio/native-ios-sdk.git", from: "1.6.0"),
],
```

Then add the product to your app target:

```swift
.target(
    name: "YourApp",
    dependencies: [
        .product(name: "AxeptioSDK", package: "native-ios-sdk"),
    ]
),
```

Add these keys to your app's `Info.plist`:

| Key                              | When you need it                                             |
| -------------------------------- | ------------------------------------------------------------ |
| `NSUserTrackingUsageDescription` | Always. The consent flow asks for App Tracking Transparency. |
| `NSCameraUsageDescription`       | If you pass `.camera` to `initialize`                        |
| `NSMicrophoneUsageDescription`   | If you pass `.microphone` to `initialize`                    |

Missing keys are reported through the `onError` handler and logged to the Xcode console.

## Initialise

Initialise the SDK once, early in the app lifecycle, for example in your `@main` app's `init()`:

```swift
import AxeptioSDK

let config = LocalConfigurationModel(
    projectId: "<PROJECT_ID>",
    version: "1.0.0",                       // your app version
    authToken: "<BEARER_TOKEN>",
    environment: .staging,                  // omit for production
    cookiesConfiguration: .flowType(.brands) // or .configId("<CONFIG_ID>")
)

Task {
    await Axeptio.shared.initialize(with: config, permissions: [], onConsentsUpdated: nil) { error in
        print("Axeptio error:", error.localizedDescription)
    }
}
```

`cookiesConfiguration` takes one of two values:

- `.flowType(.brands)` or `.flowType(.tcf)`: the SDK resolves the configuration by the user's location.
- `.configId("<CONFIG_ID>")`: the SDK uses that configuration and skips the location lookup.

`initialize` returns once the data is ready. You can await it, or start it without waiting and show the flow straight away.

## Show consent

Check `shouldDisplayConsents` before you show the flow. Then present it:

```swift
// SwiftUI
.fullScreenCover(isPresented: $showConsents) {
    Axeptio.shared.makeConsentFlow(for: .all)
}

// UIKit
Axeptio.shared.presentConsentFlow(from: someViewController, for: .all)
```

The flow moves through its steps and closes itself when the user finishes.

From SDK 1.5.0:

- To reopen only the cookie choices, for example from a privacy settings button, pass `.cookieOnly`. It never shows the ATT or permission steps, and saves the choice even while ATT is not answered. If you `switch` over `RootEntryPointType`, add `@unknown default` so new cases don't break your build.
- `.all` and `.cookieAndAttOnly` show the ATT pre-screen only while the ATT status is not determined. Once the user has answered, reopening skips it.

From SDK 1.6.0, `.all` shows the permissions step only while a requested permission is not answered:

- Granted, denied, restricted and partial all count as answered, also when the user changed the permission in Settings.
- Closing the step without answering the system prompt does not count, so the step shows again on reopen.
- `.permissionsOnly` always shows the step.

To react to the status as it changes, read `consentStatus`:

```swift
.task {
    for await status in Axeptio.shared.consentStatus {
        switch status {
        case .ready(let shouldDisplayConsents):
            showConsents = shouldDisplayConsents
        case .notInitialized:
            break
        case .configFetchFailed:
            break // the error went to onError; initialize again to retry
        }
    }
}
```

Retry `configFetchFailed` with the policy of [Retry after ConfigFetchFailed](./native-android.md#retry-after-configfetchfailed) in the Android guide: only after a network error, once the device is online, at most 3 attempts after 2 s, 4 s and 8 s (a recommendation), and never after an invalid token or a missing configuration.

Follow [Consent workflow](../getting-started/consent-workflow.md) for when to show the flow, and [Screens](../ui/screens.md) and [Accessibility](../ui/accessibility.md) for the screen content.

The look of the screens comes from the back office only: colours, texts, images and layout. The SDK has no theme setting in code. See [Labels, images and layout](../ui/screens.md#labels-images-and-layout).

From SDK 1.6.0:

- **Toggle all.** A Brands category shows its "Toggle all" switch only when the option is on for that step in the back office, and the category has a vendor the user can switch. Earlier versions showed it without checking the option. To keep the switch, turn the option on. Each vendor keeps its own switch, and the Google Consent Mode step keeps its "Toggle all".
- **Category image size.** On the choices screen, each Brands category image is drawn at the size set in the back office: small (38 pt), medium (46 pt) or large (57 pt). Without a size, it is large, as before. The image is never cropped.

The switch option and the image size need mobile API 0.29.0 or later. See [Labels, images and layout](../ui/screens.md#labels-images-and-layout) for the fields.

## Read and share consent

Read the stored consent with these properties on `Axeptio.shared`:

| Property                | What it returns                                           |
| ----------------------- | --------------------------------------------------------- |
| `isInitialized`         | `true` once the SDK has loaded its data                   |
| `shouldDisplayConsents` | Whether the flow should be shown (async)                  |
| `axeptioToken`          | The user token that identifies this user                  |
| `tcString`              | The IAB TC string, also stored as `IABTCF_TCString`       |
| `brandsVendorConsents`  | Brands vendor consents, keyed by vendor name              |
| `tcfVendorConsents`     | TCF vendor consents, keyed by vendor ID                   |
| `googleConsentMode`     | The four Google Consent Mode v2 signals, or `nil` (async) |

To react to changes, pass an `onConsentsUpdated` closure to `initialize`. It runs whenever the stored consent changes.

To share the consent with a web page, read `axeptioToken` and open the page with it in the `axeptio_token` query parameter. See [WebView consent sharing](./webview-consent-sharing.md).

To clear the consent, for example on sign-out, call `Axeptio.shared.clearConsentData()`. The SDK keeps the user token.

## Events

The SDK sends analytics events for you. The events are the same as those of the WebView and Android SDKs:

| Event                                             | Sent when                                          |
| ------------------------------------------------- | -------------------------------------------------- |
| `app:open`, `app:close`                           | The app goes to the foreground or background       |
| `cookies:loaded`                                  | After each `app:open`, with session metadata       |
| `cookies:open`, `cookies:close`                   | The consent flow is shown or closed                |
| `cookies:consent:accept`, `reject`, `partial`     | The user confirms a choice                         |
| `cookies:consent:auto-accept`                     | A consent is saved automatically (since 1.5.0)     |
| `cookies:vendors:toggle:on` / `off`               | One vendor switch changes                          |
| `cookies:vendors:toggleall:on` / `off`            | The master switch changes                          |
| `cookies:googleconsenttypes:toggle:on` / `off`    | One Google Consent Mode switch changes             |
| `cookies:googleconsenttypes:toggleall:on` / `off` | The Google Consent Mode master switch changes      |
| `cookies:expiration:change`                       | The consent lifetime changes (since 1.5.0)         |
| `app:att:authorized`, `app:att:denied`            | The ATT answer is known                            |

Every event carries the user token and describes the configuration in use. The SDK also reads the visitor's country and subdivision for location-based configurations.

Every request to the analytics endpoint carries `X-Mobile-Platform: ios` and `X-Device-OS: ios`. Configuration requests carry `X-Axeptio-Token`, so Axeptio can count the visit.

### ATT and analytics

Analytics events wait until the user answers App Tracking Transparency:

- While the answer is not known, events queue on the device, up to 500 events. Only the ATT answer itself is sent.
- When the user authorizes tracking, the queued events are sent.
- When the user denies tracking, the queued events are deleted. Only the ATT events and the consent record are sent.

### Server-side events

When Axeptio turns on server-side events for your project, the server records `cookies:loaded` and the consent outcomes itself and drops the SDK's copies. Nothing changes in your app. Details: [Server-emitted events](../api-reference/events.md#server-emitted-events).

### Google Consent Mode v2

When the configuration has Google Consent Mode on, forward the four signals to Firebase Analytics. Set the Firebase defaults to denied in `Info.plist` first. Then forward each update in the event listener:

```swift
let listener = AxeptioEventListener()
listener.onGoogleConsentModeUpdate = { consent in
    var settings: [ConsentType: ConsentStatus] = [:]
    for (type, status) in consent.toMap() {
        settings[ConsentType(rawValue: type.rawValue)] = ConsentStatus(rawValue: status.rawValue)
    }
    Analytics.setConsent(settings)
}
Axeptio.shared.setEventListener(listener)
```

See [Events](../api-reference/events.md) for the full event reference.

## Accessibility

The SDK's screens are built for VoiceOver, Dynamic Type and touch-target size. Any screen you add around them must meet WCAG 2.2 AA. See [Accessibility](../ui/accessibility.md).

## Reference

The SDK's [README](https://github.com/axeptio/native-ios-sdk/blob/master/README.md) is the API reference. Go there for:

| Topic                                            | README section                                                                                                                     |
| ------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------- |
| Init parameters                                  | [Before you start](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#before-you-start)                               |
| Installation, SPM and XCFramework                | [Installation](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#installation)                                       |
| Pin a configuration                              | [Configuration ID (optional)](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#configuration-id-optional)           |
| Staging                                          | [Environment (optional)](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#environment-optional)                     |
| System permissions and Info.plist keys           | [Requesting iOS permissions](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#requesting-ios-permissions)           |
| `ConsentStatus` values                           | [ConsentStatus reference](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#consentstatus-reference)                 |
| When the SDK asks again                          | [When the SDK asks again](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#when-the-sdk-asks-again)                 |
| Consent queries and `getRemainingDaysForConsent` | [Consent queries](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#consent-queries)                                 |
| Clearing consent                                 | [Clearing consent data](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#clearing-consent-data)                     |
| Listener closures                                | [SDK events](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#sdk-events)                                           |
| Consent Mode signals and TCF mapping             | [Google Consent Mode v2](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#google-consent-mode-v2)                   |
| `IABTCF_*` keys                                  | [IAB TCF storage (Publisher flow)](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#iab-tcf-storage-publisher-flow) |
| GPP keys                                         | [IAB GPP storage (Brands flow)](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#iab-gpp-storage-brands-flow)       |
| Analytics events                                 | [Analytics events](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#analytics-events)                               |
| App Tracking Transparency                        | [App Tracking Transparency](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#app-tracking-transparency)             |
| Error handling                                   | [Handling errors](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#handling-errors)                                 |
| Languages                                        | [Localization](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#localization)                                       |
| Network and data collected                       | [Network and data collected](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#network-and-data-collected)           |
| Migrating from the WebView SDK                   | [Migrating from the WebView SDK](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#migrating-from-the-webview-sdk)   |
| Example app                                      | [Example App](https://github.com/axeptio/native-ios-sdk/blob/master/README.md#example-app)                                         |

## Troubleshooting

| Symptom                                  | Likely cause                                | What to do                                                                                                  |
| ---------------------------------------- | ------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| Error about a missing Info.plist key     | Usage description not added                 | Add the key listed in [Install](#install).                                                                  |
| `shouldDisplayConsents` is always `true` | `initialize` has not finished               | Await `initialize`, or read `consentStatus`.                                                                |
| Consent flow shows in English only       | The app does not localise for that language | Add the language to your app's localisations. iOS shows a framework's language only if the app supports it. |
| Events are missing                       | ATT not answered, or denied                 | Check the ATT answer. Denied tracking deletes queued events.                                                |
| `configFetchFailed`                      | Network error, or bad bearer token          | Read the error in `onError`. Call `initialize` again to retry.                                              |
| Calls fail on the staging host           | Project not set up on staging               | Ask Axeptio to enable the project on staging.                                                               |

For the API behind the SDK, see the [API overview](../api-reference/overview.md).
