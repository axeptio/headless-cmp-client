# Android app with the Axeptio Kotlin SDK

Use this guide when your Android app uses the Axeptio native Android SDK. The SDK shows the consent screens and syncs the user's choices with the Axeptio headless API.

The headless API is a requirement of the SDK. Your app needs a bearer token and a project. The SDK calls the API for you.

If you want to draw your own screens and call the API yourself, see [Native app with its own UI](./headless-native-app.md).

## Versions

This guide covers:

| Component   | Version                                                                                                           |
| ----------- | ----------------------------------------------------------------------------------------------------------------- |
| Android SDK | 1.5.0 or later. Current version: see [Compatibility](../compatibility.md). Events marked "since 1.5.0" need 1.5.0 |
| Mobile API  | 0.28.0 or later. Current version: see [Compatibility](../compatibility.md)                                        |

## Requirements

- An Axeptio project set up for mobile in the back-office. See [Onboarding](../getting-started/onboarding.md).
- A bearer token for the project. See [Credentials](../getting-started/credentials.md).
- A project ID, and a configuration ID (`configId`) if you pin one. See [Identifiers](../getting-started/identifiers.md).
- Android 8.0 (API 26) or later, `minSdk 26`, with SDK 1.7.0 or later. For older SDK versions, see [Minimum Android version](../compatibility.md#minimum-android-version). Some permission types are not available on every Android version: see [Permission types by Android version](#permission-types-by-android-version).
- `compileSdk 36` or later, JDK 21, and Kotlin 2.2 or later.
- A staging host for testing, selected with `environment = AxeptioEnvironment.Staging` in debug builds only. Use production for live data.

Keep the bearer token out of source control. Load it from `local.properties` into `BuildConfig`, or from your server. See [Keep the token in local.properties](#keep-the-token-in-localproperties). `BuildConfig` keeps the token out of source control only: it does not make the token secret. See [Secure storage recommendations](../getting-started/authentication.md#secure-storage-recommendations).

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

### Permission types by Android version

This section applies to SDK 1.7.0 or later. Each `AxeptioPermission` type uses the permission names of the Android version the device runs. These types change with the version:

| Type                   | Device API level | Android permissions                                                                            |
| ---------------------- | ---------------- | ---------------------------------------------------------------------------------------------- |
| `Notifications`        | 26 to 32         | Not available: no card                                                                         |
| `Notifications`        | 33 or later      | `POST_NOTIFICATIONS`                                                                           |
| `Fitness` (motion)     | 26 to 28         | Not available: no card                                                                         |
| `Fitness` (motion)     | 29 or later      | `ACTIVITY_RECOGNITION`                                                                         |
| `PhotoLibrary`         | 26 to 32         | `READ_EXTERNAL_STORAGE`                                                                        |
| `PhotoLibrary`         | 33 or later      | `READ_MEDIA_IMAGES` and `READ_MEDIA_VIDEO`, plus `READ_MEDIA_VISUAL_USER_SELECTED` from API 34 |
| `Bluetooth`            | 26 to 30         | `BLUETOOTH`, `BLUETOOTH_ADMIN` and `ACCESS_FINE_LOCATION`                                      |
| `Bluetooth`            | 31 or later      | `BLUETOOTH_SCAN` and `BLUETOOTH_CONNECT`                                                       |
| `BodySensors` (health) | 26 to 35         | `BODY_SENSORS`                                                                                 |
| `BodySensors` (health) | 36 or later      | `BODY_SENSORS` or `health.READ_HEART_RATE`, by `targetSdk` (see below)                         |

The other types use the same permissions on every version.

- **Types that are not available:** those versions have no runtime permission to request: notifications are allowed by default, and motion needs no permission. The SDK leaves their cards out and reports no error. If no card is left, the consent flow skips the permissions step.
- **Bluetooth below API 31:** the system asks for the location only. The answer also counts for the `LocationFine` card.
- **Manifest:** if your app supports the older versions, declare their permissions too. Set `android:maxSdkVersion` to `32` for `READ_EXTERNAL_STORAGE`, and to `30` for `BLUETOOTH` and `BLUETOOTH_ADMIN`. Do not limit `ACCESS_FINE_LOCATION` if you also use `LocationFine`.
- **Health from API 36:** the SDK requests both names, and the system asks for the one your app declares. It depends on your `targetSdk`:
  - `targetSdk` 35 or lower: declare `BODY_SENSORS` only, without `android:maxSdkVersion`.
  - `targetSdk` 36 or later: declare `BODY_SENSORS` with `android:maxSdkVersion="35"`, and `android.permission.health.READ_HEART_RATE`. Android also requires an activity that shows your privacy policy. It must handle `android.intent.action.VIEW_PERMISSION_USAGE` in the `android.intent.category.HEALTH_PERMISSIONS` category. See the [Android 16 behaviour changes](https://developer.android.com/about/versions/16/behavior-changes-16).

## Initialise

Initialise the SDK once, in your `Application.onCreate()`:

```kotlin
import android.app.Application
import io.axeptio.sdk.AxeptioSDK
import io.axeptio.sdk.configuration.AxeptioService

class MyApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        AxeptioSDK.initialize(this) {
            projectId = BuildConfig.AXEPTIO_PROJECT_ID
            appVersion = BuildConfig.VERSION_NAME
            token = BuildConfig.AXEPTIO_TOKEN
            targetService = AxeptioService.Brands  // or AxeptioService.Publisher for IAB TCF
            environment = axeptioEnvironment       // from src/debug or src/release
            // configId = BuildConfig.AXEPTIO_CONFIG_ID  // optional, pins one configuration
        }
    }
}
```

The `BuildConfig` fields come from `local.properties`, and `axeptioEnvironment` comes from the build type. The next sections show both.

Register the class in `AndroidManifest.xml`: `<application android:name=".MyApplication" ...>`.

`targetService` picks the flow:

- `AxeptioService.Brands` is the default. The SDK picks the configuration for the user's location.
- `AxeptioService.Publisher` runs the IAB TCF flow.

A pinned `configId` decides the flow. The SDK then ignores the location and the device language. Consent is stored per configuration. If the resolved configuration changes, the user is asked again.

### Keep the token in local.properties

Put the identifiers in `local.properties`, at the root of the project. Android Studio adds this file to `.gitignore`, so it stays out of source control.

This setup keeps the token out of source control only. It does not keep the token secret. A `BuildConfig` field is compiled into the APK, and anything compiled into the APK can be extracted. The token grants full access to your project, so treat it like a password. The SDK takes the token at `initialize()`, so the token must be on the device. For a release build, prefer to fetch it from your backend and keep it in secure storage, as [Secure storage recommendations](../getting-started/authentication.md#secure-storage-recommendations) describes.

Add these keys:

```properties
axeptio.projectId=<PROJECT_ID>
axeptio.token.staging=<STAGING_BEARER_TOKEN>
axeptio.token.production=<PRODUCTION_BEARER_TOKEN>
axeptio.configId=<CONFIG_ID>
```

`axeptio.configId` is optional. Leave it out unless you pin a configuration.

Copy each token whole. A token can end with `.`, and a truncated token fails with `InvalidAuthToken`. See [Credentials](../getting-started/credentials.md).

In `app/build.gradle.kts`, read the file and turn the values into `BuildConfig` fields. From AGP 9, `BuildConfig` is off by default: turn it on with `buildConfig = true`, or `BuildConfig.AXEPTIO_TOKEN` does not compile. Debug builds get the staging token, and release builds get the production token:

```kotlin
import java.util.Properties

val localProperties = Properties().apply {
    val file = rootProject.file("local.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

fun localValue(key: String): String = localProperties.getProperty(key, "")

fun quoted(value: String): String = "\"$value\""

android {
    buildFeatures {
        buildConfig = true // off by default from AGP 9
    }

    defaultConfig {
        buildConfigField("String", "AXEPTIO_PROJECT_ID", quoted(localValue("axeptio.projectId")))
        buildConfigField("String", "AXEPTIO_CONFIG_ID", quoted(localValue("axeptio.configId")))
    }

    buildTypes {
        debug {
            buildConfigField("String", "AXEPTIO_TOKEN", quoted(localValue("axeptio.token.staging")))
        }
        release {
            buildConfigField("String", "AXEPTIO_TOKEN", quoted(localValue("axeptio.token.production")))
        }
    }
}
```

On a CI server, write `local.properties` from your secret store before the build.

### Use staging in debug builds only

Pick the environment with a source set per build type. Release builds then never contain `AxeptioEnvironment.Staging`.

`app/src/debug/kotlin/com/example/app/AxeptioEnv.kt`:

```kotlin
package com.example.app

import io.axeptio.sdk.configuration.AxeptioEnvironment

val axeptioEnvironment = AxeptioEnvironment.Staging
```

`app/src/release/kotlin/com/example/app/AxeptioEnv.kt`:

```kotlin
package com.example.app

import io.axeptio.sdk.configuration.AxeptioEnvironment

val axeptioEnvironment = AxeptioEnvironment.Production
```

Use your app's package instead of `com.example.app`.

A shorter option is a check on `BuildConfig.DEBUG`. Add the import to `MyApplication`, and replace the `environment` line of the `initialize` block:

```kotlin
import io.axeptio.sdk.configuration.AxeptioEnvironment

// in AxeptioSDK.initialize(this) { ... }
environment = if (BuildConfig.DEBUG) AxeptioEnvironment.Staging else AxeptioEnvironment.Production
```

With this option, `AxeptioEnvironment.Staging` is still compiled into the release build, but the release build does not use it.

### Stop a release build without production values

This step is optional. Add this to `app/build.gradle.kts` to fail the `package…Release` and `bundle…Release` tasks of every release variant, product flavors included, when the production values are missing:

```kotlin
tasks.matching {
    it.name.endsWith("Release") && (it.name.startsWith("package") || it.name.startsWith("bundle"))
}.configureEach {
    val projectId = localValue("axeptio.projectId")
    val token = localValue("axeptio.token.production")
    doFirst {
        if (projectId.isBlank() || token.isBlank()) {
            throw GradleException("Set axeptio.projectId and axeptio.token.production in local.properties")
        }
    }
}
```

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

| Status              | Meaning                                              | What to do                                                                                              |
| ------------------- | ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `Ready(true)`       | Consent is needed: none yet, expired, or asked again | Call `showConsentFlow()`                                                                                |
| `Ready(false)`      | Consent is current                                   | Nothing                                                                                                 |
| `ConfigFetchFailed` | Configuration could not be fetched, none cached      | Retry only after a `Network` error. See [Retry after ConfigFetchFailed](#retry-after-configfetchfailed) |
| `NotInitialized`    | `initialize()` has not run, or `shutdown()` did      | Initialise the SDK                                                                                      |

Follow [Consent workflow](../getting-started/consent-workflow.md) for when to show the flow, and [Screens](../ui/screens.md) and [Accessibility](../ui/accessibility.md) for the screen content.

The look of the screens comes from the back office only: colours, texts, images and layout. The SDK has no theme setting in code. See [Labels, images and layout](../ui/screens.md#labels-images-and-layout).

From SDK 1.6.0:

- **Toggle all.** A Brands category shows its "Toggle all" switch only when the option is on for that step in the back office, and the category has a vendor the user can switch. Earlier versions showed it without checking the option. To keep the switch, turn the option on. Each vendor keeps its own switch, and the Google Consent Mode step keeps its "Toggle all".
- **Category image size.** On the choices screen, each Brands category image is drawn at the size set in the back office: small (38 dp), medium (46 dp) or large (57 dp). Without a size, it is large, as before. The image is never cropped.

The switch option and the image size need mobile API 0.29.0 or later. See [Labels, images and layout](../ui/screens.md#labels-images-and-layout) for the fields.

From SDK 1.5.0, reopening the flow skips the permissions step once every permission is answered. From SDK 1.7.0, the flow also skips it when none of the requested permission types is available on the device. See [Permission types by Android version](#permission-types-by-android-version).

A denied permission counts as answered. Closing the step without answering the system prompt does not, so the step shows again on reopen. `showPermissionsScreen()` always shows the step. The iOS SDK follows the same rule from 1.6.0.

Call the `show*` methods only after `initialize()`. Calling one earlier throws `SdkNotInitializedException`.

### Retry after ConfigFetchFailed

The SDK does not retry a failed configuration fetch on its own. Read the error that `onError` received for that fetch, then follow this policy:

| Error in `onError`                      | Retry?                                       | Why                                                        |
| --------------------------------------- | -------------------------------------------- | ---------------------------------------------------------- |
| `AxeptioError.Network`                  | Yes, once the device is online, with backoff | The next fetch can succeed                                 |
| `AxeptioError.InvalidAuthToken`         | Never                                        | The backend rejected the token (HTTP 401). It fails again. |
| `AxeptioError.ConfigurationUnavailable` | Never                                        | The project has no configuration. It fails again.          |
| Any other error                         | Never                                        | Report it. Do not loop on it.                              |

For a `Network` error:

1. Wait until the device has a validated network connection (`NET_CAPABILITY_VALIDATED`). `NET_CAPABILITY_INTERNET` alone is also true on a captive-portal Wi-Fi.
2. Wait for the backoff delay. We recommend at most 3 attempts, after 2 s, 4 s and 8 s.
3. Call `shutdown()`, wait until your collector sees `NotInitialized`, then call `initialize()`. Otherwise `consentStatusFlow`, which skips repeated values, can drop the next `ConfigFetchFailed`. A second `initialize()` without `shutdown()` throws `SdkAlreadyInitializedException`.
4. When the status becomes `Ready`, reset the attempt counter.
5. After the last attempt, stop. Try again at the next app start, or when the user opens your privacy settings.

The number of attempts and the delays are a recommendation, not an SDK limit. Never retry inside the `collect` block without a counter: on a bad token, that loops forever.

`onError` and `ConfigFetchFailed` can arrive in either order, so decide only when you have both. A `Network` error with a cached configuration also reaches `onError`, but the status is then `Ready` and needs no retry.

This class runs the policy from your `Application`. Waiting for a network connection needs the `ACCESS_NETWORK_STATE` permission in `AndroidManifest.xml`. The SDK does not declare it.

```kotlin
package com.example.app

import android.app.Application
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import io.axeptio.sdk.AxeptioEventListener
import io.axeptio.sdk.AxeptioSDK
import io.axeptio.sdk.configuration.AxeptioService
import io.axeptio.sdk.model.AxeptioError
import io.axeptio.sdk.model.ConsentStatus
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

class AxeptioStarter(private val app: Application) {
    private val scope = MainScope()           // onError and the collector both run on the main thread
    private val maxAttempts = 3               // recommendation, not an SDK limit
    private val backoffMs = listOf(2_000L, 4_000L, 8_000L)

    private var attempts = 0
    private var lastError: AxeptioError? = null
    private var fetchFailed = false
    private var retryJob: Job? = null
    private val seen = MutableStateFlow<ConsentStatus?>(null)  // the last status the collector saw

    fun start() {
        // Before initialize(), to hear about the first fetch too.
        AxeptioSDK.setEventListener(object : AxeptioEventListener {
            override fun onError(error: AxeptioError) {
                if (lastError == null) lastError = error  // the first error of this load
                retryIfAllowed()
            }
        })
        scope.launch {
            while (true) {
                AxeptioSDK.consentStatusFlow.collect { status ->
                    seen.value = status
                    when (status) {
                        is ConsentStatus.Ready -> attempts = 0
                        ConsentStatus.ConfigFetchFailed -> {
                            fetchFailed = true
                            retryIfAllowed()
                        }
                        else -> Unit
                    }
                }
                delay(1_000)  // the flow ends after a status read error (AxeptioError.Internal): collect it again
            }
        }
        initializeSdk()
    }

    private fun retryIfAllowed() {
        val error = lastError ?: return
        if (!fetchFailed || retryJob?.isActive == true) return
        if (error !is AxeptioError.Network) return  // InvalidAuthToken, ConfigurationUnavailable: fix the setup
        if (attempts >= maxAttempts) return          // give up until the next app start
        val wait = backoffMs[attempts]
        attempts++
        retryJob = scope.launch {
            awaitValidatedNetwork()
            delay(wait)
            seen.value = null
            AxeptioSDK.shutdown()
            // Wait until the collector sees the shutdown: the next ConfigFetchFailed is then a change,
            // which the flow can't skip as a repeat.
            seen.first { it == ConsentStatus.NotInitialized }
            initializeSdk()
        }
    }

    private fun initializeSdk() {
        lastError = null      // the SDK drops the previous instance's events after shutdown()
        fetchFailed = false   // safe: the collector saw NotInitialized, so this load's ConfigFetchFailed arrives
        AxeptioSDK.initialize(app) {
            // The same settings as in Initialise.
            projectId = BuildConfig.AXEPTIO_PROJECT_ID
            appVersion = BuildConfig.VERSION_NAME
            token = BuildConfig.AXEPTIO_TOKEN
            targetService = AxeptioService.Brands  // or AxeptioService.Publisher for IAB TCF
            environment = axeptioEnvironment       // from src/debug or src/release
            // configId = BuildConfig.AXEPTIO_CONFIG_ID  // optional, pins one configuration
        }
    }

    // Waits until the default network is validated: the system reached the internet through it.
    private suspend fun awaitValidatedNetwork() {
        val cm = app.getSystemService(ConnectivityManager::class.java)
        if (cm.getNetworkCapabilities(cm.activeNetwork).isValidated()) return
        suspendCancellableCoroutine<Unit> { cont ->
            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                    if (caps.isValidated() && cont.isActive) {
                        runCatching { cm.unregisterNetworkCallback(this) }
                        cont.resume(Unit)
                    }
                }
            }
            cm.registerDefaultNetworkCallback(callback)
            cont.invokeOnCancellation { runCatching { cm.unregisterNetworkCallback(callback) } }
        }
    }

    private fun NetworkCapabilities?.isValidated() =
        this?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
}
```

Call `AxeptioStarter(this).start()` in `Application.onCreate()`, in place of the `initialize()` call of [Initialise](#initialise). `AxeptioError.Network` covers `NetworkFailure.Connectivity`, `Server(statusCode)` and `InvalidResponse`. Other `AxeptioError` cases may come in minor releases. The `!is AxeptioError.Network` check above leaves them out of the retry. `setEventListener()` replaces the previous listener, so put the callbacks of [Events](#events) in this listener too. If reading the status fails, `onError` receives `AxeptioError.Internal`, and `consentStatusFlow` emits `NotInitialized` and ends. The `while` loop above then collects it again.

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
| `cookies:consent:auto-accept`                     | A consent is saved automatically (since 1.5.0)     |
| `cookies:vendors:toggle:on` / `off`               | One vendor switch changes                          |
| `cookies:vendors:toggleall:on` / `off`            | The master switch changes                          |
| `cookies:googleconsenttypes:toggle:on` / `off`    | One Google Consent Mode switch changes             |
| `cookies:googleconsenttypes:toggleall:on` / `off` | The Google Consent Mode master switch changes      |
| `cookies:expiration:change`                       | The consent lifetime changes (since 1.5.0)         |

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

| Symptom                                | Likely cause                             | What to do                                                                                                                            |
| -------------------------------------- | ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `SdkNotInitializedException`           | A `show*` method ran before `initialize` | Initialise in `Application.onCreate()`.                                                                                               |
| `SdkAlreadyInitializedException`       | `initialize` ran twice                   | Call `shutdown()` first, then `initialize()`.                                                                                         |
| Build fails with a Kotlin or JDK error | Toolchain older than the SDK needs       | Use Kotlin 2.2 or later, JDK 21, and `compileSdk 36` or later.                                                                        |
| `ConfigFetchFailed`                    | Network error, or bad bearer token       | Read the error in `onError`. Retry only after a `Network` error: see [Retry after ConfigFetchFailed](#retry-after-configfetchfailed). |
| Consent flow shows in English only     | App strips locales at build time         | Keep the locales you need in `resourceConfigurations` or `localeFilters`.                                                             |
| Calls fail on the staging host         | Project not set up on staging            | Ask Axeptio to enable the project on staging.                                                                                         |
| `InvalidAuthToken`                     | Token truncated, or wrong environment    | Copy the whole token, with any final `.`. Use the token of that environment.                                                          |

For the API behind the SDK, see the [API overview](../api-reference/overview.md).
