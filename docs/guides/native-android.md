# Android app with the Axeptio Kotlin SDK

Use this guide when your Android app uses the Axeptio native Android SDK. The SDK shows the consent screens and syncs the user's choices with the Axeptio headless API.

The headless API is a requirement of the SDK. Your app needs a bearer token and a project. The SDK calls the API for you.

If you want to draw your own screens and call the API yourself, see [Native app with its own UI](./headless-native-app.md).

## Versions

This guide covers:

| Component   | Version                                                                                                                   |
| ----------- | ------------------------------------------------------------------------------------------------------------------------- |
| Android SDK | 1.4.1. Events marked "SDK release after 1.4.1" need the next release                                                      |
| Mobile API  | 0.28.0. Production runs 0.27.0 until 0.28.0 ships: check `GET /mobile/changelog`. Server-side events need 0.27.0 or later |

## Requirements

- An Axeptio project set up for mobile in the back-office. See [Onboarding](../getting-started/onboarding.md).
- A bearer token for the project. See [Credentials](../getting-started/credentials.md).
- A project ID, and a configuration ID (`configId`) if you pin one. See [Identifiers](../getting-started/identifiers.md).
- Android 13 (API 33) or later. `minSdk 33`.
- `compileSdk 36` or later, JDK 21, and Kotlin 2.2 or later.
- A staging host for testing, selected with `environment = AxeptioEnvironment.Staging`. Use production for live data.

Keep the bearer token out of source control. Load it from your build configuration or your server.

## Install

Add the Axeptio Maven repository to `settings.gradle.kts`:

```kotlin
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven {
            url = uri("https://raw.githubusercontent.com/axeptio/native-android-sdk/master/maven")
        }
    }
}
```

Add the dependency to your app module. Use the latest version from the [releases page](https://github.com/axeptio/native-android-sdk/releases):

```kotlin
dependencies {
    implementation("io.axeptio:sdk:<SDK_VERSION>")
}
```

A new release can take a few minutes to become resolvable, because the repository is served through a cache.

The SDK declares the `INTERNET` permission. Gradle merges it into your app.

If you ask the SDK to manage Android runtime permissions, declare each matching permission in `AndroidManifest.xml`. See the [SDK README](https://github.com/axeptio/native-android-sdk#requesting-android-runtime-permissions) for the table.

Minification needs no extra configuration. The SDK ships its own R8 rules.

## Initialise

Initialise the SDK once, in your `Application.onCreate()`:

```kotlin
import android.app.Application
import io.axeptio.sdk.AxeptioSDK
import io.axeptio.sdk.configuration.AxeptioEnvironment
import io.axeptio.sdk.configuration.AxeptioService

class MyApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        AxeptioSDK.initialize(this) {
            projectId = "<PROJECT_ID>"
            appVersion = "1.0.0"                   // your app's version name
            token = "<BEARER_TOKEN>"
            targetService = AxeptioService.Brands  // or AxeptioService.Publisher for IAB TCF
            environment = AxeptioEnvironment.Staging // omit for production
            // configId = "<CONFIG_ID>"            // optional, pins one configuration
        }
    }
}
```

Register the class in `AndroidManifest.xml`: `<application android:name=".MyApplication" ...>`.

`targetService` picks the flow:

- `AxeptioService.Brands` is the default. The SDK picks the configuration for the user's location.
- `AxeptioService.Publisher` runs the IAB TCF flow.

A pinned `configId` decides the flow. The SDK then ignores the location and the device language. Consent is stored per configuration. If the resolved configuration changes, the user is asked again.

## Show consent

Collect the consent status in your activity and show the flow when it is needed:

```kotlin
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import io.axeptio.sdk.AxeptioSDK
import io.axeptio.sdk.model.ConsentStatus
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                AxeptioSDK.consentStatusFlow.collect { status ->
                    if (status is ConsentStatus.Ready && status.shouldDisplayConsents) {
                        AxeptioSDK.showConsentFlow(this@MainActivity)
                    }
                }
            }
        }
    }
}
```

| Status              | Meaning                                              | What to do                             |
| ------------------- | ---------------------------------------------------- | -------------------------------------- |
| `Ready(true)`       | Consent is needed: none yet, expired, or asked again | Call `showConsentFlow()`               |
| `Ready(false)`      | Consent is current                                   | Nothing                                |
| `ConfigFetchFailed` | Configuration could not be fetched, none cached      | Call `shutdown()`, then `initialize()` |
| `NotInitialized`    | `initialize()` has not run, or `shutdown()` did      | Initialise the SDK                     |

Follow [Consent workflow](../getting-started/consent-workflow.md) for when to show the flow, and [Screens](../ui/screens.md) and [Accessibility](../ui/accessibility.md) for the screen content.

From the SDK release after 1.4.1, reopening the flow skips the permissions step once every permission is allowed. If a permission was denied, that release may still show the permissions step on reopen; a fix is planned for the following patch release.

Call the `show*` methods only after `initialize()`. Calling one earlier throws `SdkNotInitializedException`.

## Read and share consent

Read consent with the query methods. They answer on the main thread:

```kotlin
AxeptioSDK.getAxeptioToken { result ->
    result.onSuccess { token -> /* String? */ }
}

AxeptioSDK.getTcfTcString { result ->
    result.onSuccess { tcString -> /* String? */ }
}

AxeptioSDK.getBrandsVendorConsents { result ->
    result.onSuccess { consents -> /* Map<String, Boolean> */ }
}

AxeptioSDK.getRemainingDaysForConsent { result ->
    result.onSuccess { days -> /* Int */ }
}
```

To clear the consent, for example on sign-out, call `clearConsentData()` from a coroutine.

The SDK has no URL helper for WebViews. To share the consent with a web page, read `getAxeptioToken` and add the token to the URL yourself, as the `axeptio_token` query parameter. See [WebView consent sharing](./webview-consent-sharing.md). Do not put the bearer token in the URL.

## Events

The SDK sends analytics events for you. Set an event listener to hear about screens and consent changes:

```kotlin
AxeptioSDK.setEventListener(object : AxeptioEventListener {
    override fun onConsentFlowClosed() { /* the consent UI went away */ }
    override fun onConsentsUpdated() { /* re-read the consent */ }
    override fun onError(error: AxeptioError) { /* log it */ }
})
```

The analytics events are the same as those of the iOS and WebView SDKs:

| Event                                             | Sent when                                          |
| ------------------------------------------------- | -------------------------------------------------- |
| `app:open`, `app:close`                           | The app goes to the foreground or background       |
| `cookies:loaded`                                  | After each `app:open`, with session metadata       |
| `cookies:open`, `cookies:close`                   | The consent flow is shown or closed                |
| `cookies:consent:accept`, `reject`, `partial`     | The user confirms a choice                         |
| `cookies:consent:auto-accept`                     | A consent is saved automatically (SDK after 1.4.1) |
| `cookies:vendors:toggle:on` / `off`               | One vendor switch changes                          |
| `cookies:vendors:toggleall:on` / `off`            | The master switch changes                          |
| `cookies:googleconsenttypes:toggle:on` / `off`    | One Google Consent Mode switch changes             |
| `cookies:googleconsenttypes:toggleall:on` / `off` | The Google Consent Mode master switch changes      |
| `cookies:expiration:change`                       | The consent lifetime changes (SDK after 1.4.1)     |

The Android SDK has no App Tracking Transparency step, so it sends these events without waiting for an answer.

Every event carries the user token and describes the configuration in use. Configuration requests carry `X-Axeptio-Token`, so Axeptio can count the visit.

### Server-side events

When Axeptio turns on server-side events for your project, the server records `cookies:loaded` and the consent outcomes itself and drops the SDK's copies. Nothing changes in your app. Details: [Server-emitted events](../api-reference/events.md#server-emitted-events).

### Google Consent Mode v2

When the configuration has Google Consent Mode on, forward the four signals to Firebase Analytics. Set the Firebase defaults to denied in `AndroidManifest.xml` first. Then forward each update from the listener:

```kotlin
override fun onGoogleConsentModeUpdate(consent: GoogleConsentV2) {
    Firebase.analytics.setConsent(
        consent.toMap().entries.associate { (type, status) ->
            FirebaseAnalytics.ConsentType.valueOf(type.name) to FirebaseAnalytics.ConsentStatus.valueOf(status.name)
        }
    )
}
```

See [Events](../api-reference/events.md) for the full event reference.

## Accessibility

The SDK's screens are built for TalkBack, font scaling and touch-target size. Any screen you add around them must meet WCAG 2.2 AA. See [Accessibility](../ui/accessibility.md).

## Reference

The SDK's [README](https://github.com/axeptio/native-android-sdk/blob/master/README.md) is the API reference. Go there for:

| Topic                                | README section                                                                                                                                       |
| ------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| Init parameters                      | [Before you start](https://github.com/axeptio/native-android-sdk/blob/master/README.md#before-you-start)                                             |
| Installation, R8 and dependencies    | [Installation](https://github.com/axeptio/native-android-sdk/blob/master/README.md#installation)                                                     |
| Pin a configuration                  | [Configuration ID (optional)](https://github.com/axeptio/native-android-sdk/blob/master/README.md#configuration-id-optional)                         |
| Staging                              | [Environment (optional)](https://github.com/axeptio/native-android-sdk/blob/master/README.md#environment-optional)                                   |
| System permissions                   | [Requesting Android runtime permissions](https://github.com/axeptio/native-android-sdk/blob/master/README.md#requesting-android-runtime-permissions) |
| Logging                              | [Logging](https://github.com/axeptio/native-android-sdk/blob/master/README.md#logging)                                                               |
| `ConsentStatus` values               | [ConsentStatus reference](https://github.com/axeptio/native-android-sdk/blob/master/README.md#consentstatus-reference)                               |
| When the SDK asks again              | [When the SDK asks again](https://github.com/axeptio/native-android-sdk/blob/master/README.md#when-the-sdk-asks-again)                               |
| Consent queries and `ttlDays`        | [Consent queries](https://github.com/axeptio/native-android-sdk/blob/master/README.md#consent-queries)                                               |
| Clearing and shutting down           | [Clearing consent data](https://github.com/axeptio/native-android-sdk/blob/master/README.md#clearing-consent-data)                                   |
| Listener callbacks                   | [SDK events](https://github.com/axeptio/native-android-sdk/blob/master/README.md#sdk-events)                                                         |
| Consent Mode signals and TCF mapping | [Google Consent Mode v2](https://github.com/axeptio/native-android-sdk/blob/master/README.md#google-consent-mode-v2)                                 |
| `IABTCF_*` keys                      | [IAB TCF storage (Publisher flow)](https://github.com/axeptio/native-android-sdk/blob/master/README.md#iab-tcf-storage-publisher-flow)               |
| GPP keys                             | [IAB GPP storage (Brands flow)](https://github.com/axeptio/native-android-sdk/blob/master/README.md#iab-gpp-storage-brands-flow)                     |
| Analytics events                     | [Analytics events](https://github.com/axeptio/native-android-sdk/blob/master/README.md#analytics-events)                                             |
| Upgrading from 1.2.x                 | [Upgrading from 1.2.x](https://github.com/axeptio/native-android-sdk/blob/master/README.md#upgrading-from-12x)                                       |
| Upgrading from 1.0.1                 | [Upgrading from 1.0.1](https://github.com/axeptio/native-android-sdk/blob/master/README.md#upgrading-from-101)                                       |
| Error handling                       | [Handling errors](https://github.com/axeptio/native-android-sdk/blob/master/README.md#handling-errors)                                               |
| Java                                 | [Java](https://github.com/axeptio/native-android-sdk/blob/master/README.md#java)                                                                     |
| Languages                            | [Localization](https://github.com/axeptio/native-android-sdk/blob/master/README.md#localization)                                                     |
| Network and data collected           | [Network and data collected](https://github.com/axeptio/native-android-sdk/blob/master/README.md#network-and-data-collected)                         |
| Migrating from the WebView SDK       | [Migrating from the WebView SDK](https://github.com/axeptio/native-android-sdk/blob/master/README.md#migrating-from-the-webview-sdk)                 |
| Example app                          | [Example App](https://github.com/axeptio/native-android-sdk/blob/master/README.md#example-app)                                                       |

## Troubleshooting

| Symptom                                | Likely cause                             | What to do                                                                    |
| -------------------------------------- | ---------------------------------------- | ----------------------------------------------------------------------------- |
| `SdkNotInitializedException`           | A `show*` method ran before `initialize` | Initialise in `Application.onCreate()`.                                       |
| `SdkAlreadyInitializedException`       | `initialize` ran twice                   | Call `shutdown()` first, then `initialize()`.                                 |
| Build fails with a Kotlin or JDK error | Toolchain older than the SDK needs       | Use Kotlin 2.2 or later, JDK 21, and `compileSdk 36` or later.                |
| `ConfigFetchFailed`                    | Network error, or bad bearer token       | Read the error in `onError`. Call `shutdown()`, then `initialize()` to retry. |
| Consent flow shows in English only     | App strips locales at build time         | Keep the locales you need in `resourceConfigurations` or `localeFilters`.     |
| Calls fail on the staging host         | Project not set up on staging            | Ask Axeptio to enable the project on staging.                                 |

For the API behind the SDK, see the [API overview](../api-reference/overview.md).
