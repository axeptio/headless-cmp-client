# Other platforms (headless API)

Use this guide when your app runs on React Native, Flutter, Unity or a web view, and you call the Axeptio headless API directly. There is no Axeptio SDK for these platforms in this guide.

Your app owns the screens, the storage and the retries. Axeptio provides the configuration, the consent records and the analytics intake.

Pick your platform:

| Platform                 | Guide                                                   |
| ------------------------ | ------------------------------------------------------- |
| React Native (Expo)      | [React Native guide](./react-native.md)                 |
| Flutter                  | [Flutter](#flutter)                                     |
| Unity                    | [Unity](#unity)                                         |
| Web view in a native app | [WebView consent sharing](./webview-consent-sharing.md) |

For a native iOS or Android app with its own screens, see [Native app with its own UI](./headless-native-app.md). For the Axeptio SDKs, see the [iOS SDK](./native-ios.md) and the [Android SDK](./native-android.md).

## Versions

This guide covers:

| Component  | Version                                                                                                                                                                                                                                                                         |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Mobile API | 0.28.0 or later. Current version: see [Compatibility](../compatibility.md). 0.28.0 adds server-side `cookies:open`, `app:open` counted as a page view, `source` inferred from `userAgent`, missing event fields filled from `cookies:loaded`, and `403` on another project's ID |

## Requirements

- An Axeptio project set up for mobile in the back-office. See [Onboarding](../getting-started/onboarding.md).
- A bearer token for the project. See [Credentials](../getting-started/credentials.md).
- A configuration ID (`configId`) from `GET /mobile/configurations/{projectId}`. See [Identifiers](../getting-started/identifiers.md).
- A consent token for each user, from `GET /mobile/token`. Store it and reuse it. See [Identifiers](../getting-started/identifiers.md#user-token-consent-token).
- A staging host for testing: `https://staging-api.axeptio.tech`. Use `https://headless-api.axeptio.tech` for live data.

Keep the bearer token out of the app bundle and out of any web page. Make the calls from your app's own backend, or from secure storage in the app.

## Install

Your platform needs only an HTTP client and a JSON library. The headless API has no SDK for these platforms.

## Initialise

Run these steps once per app launch, in this order:

1. Read the stored consent token. If there is none, call `GET /mobile/token` and store the result.
2. Call `GET /mobile/configurations/<PROJECT_ID>` to get the configuration and its `configId`.
3. Call `GET /mobile/vendors/<PROJECT_ID>/<CONFIG_ID>` for the vendor list.
4. Call `GET /mobile/client/<PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>` to check for existing consent.

If step 4 returns `{"accept": false}` with no `preferences`, or `404`, the user has not consented yet.

```sh
curl "https://staging-api.axeptio.tech/mobile/token" \
  -H "Authorization: Bearer <BEARER_TOKEN>"

curl "https://staging-api.axeptio.tech/mobile/configurations/<PROJECT_ID>" \
  -H "Authorization: Bearer <BEARER_TOKEN>"

curl "https://staging-api.axeptio.tech/mobile/vendors/<PROJECT_ID>/<CONFIG_ID>" \
  -H "Authorization: Bearer <BEARER_TOKEN>"

curl "https://staging-api.axeptio.tech/mobile/client/<PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>" \
  -H "Authorization: Bearer <BEARER_TOKEN>"
```

## Show consent

Build your own consent screen in your app's UI framework. Show one switch per vendor, using the vendor `name` values. Give the accept and reject actions equal weight.

Follow [Consent workflow](../getting-started/consent-workflow.md) for the flow, [Screens](../ui/screens.md) for the content, and [Accessibility](../ui/accessibility.md) for the requirements.

When the user confirms, submit the choice:

```sh
curl -X POST "https://staging-api.axeptio.tech/mobile/consents/<PROJECT_ID>/cookies/<CONFIG_ID>" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  -H "X-Device-OS: <ios|android>" \
  -d '{
    "accept": true,
    "token": "<CONSENT_TOKEN>",
    "preferences": {
      "vendors": {
        "<VENDOR_NAME>": true
      }
    }
  }'
```

Send `X-Mobile-Platform: headless` and `X-Device-OS` on this call too: they set the `source` of the outcome event the server emits (see [Platform header](#platform-header)). Send every vendor shown in `preferences.vendors`, with `true` or `false`. Use vendor `name` values, not IDs. The body must be 100 KB or smaller. Retry failed submissions with exponential backoff, and keep the pending choice on the device until the server accepts it.

For the full payload, see [Consent model](../getting-started/consent-model.md).

## Read and share consent

Read the stored consent with `GET /mobile/client/<PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>`. The read response returns `_id`, not `consentId`.

To share the consent with a web page, open the page with the same consent token in the `axeptio_token` query parameter. See [WebView consent sharing](./webview-consent-sharing.md). Never put the bearer token in a URL.

### When to ask again

Show the screens again when the consent lifetime has passed, when `askNewConsent` is on and a new vendor appears, or when another configuration is resolved. Keep the same consent token: submit the new choice under it. Rules: [When to ask again](../getting-started/consent-workflow.md#when-to-ask-again).

### Clear consent

There is no delete endpoint: drop the cached consent and the token, then get a new token from `GET /mobile/token`. Steps: [Clear consent](../getting-started/consent-workflow.md#clear-consent).

### Languages

Pick the configuration in the device language, or pass `language` to the geolocation call. Details: [Languages](../getting-started/consent-workflow.md#languages).

## Platform header

Headless apps send `X-Mobile-Platform: headless`, whatever the stack: React Native, Flutter, Unity, a web view or your own native code. `ios` and `android` are reserved for the Axeptio native SDKs. Send the device OS separately, in `X-Device-OS: ios` or `X-Device-OS: android`.

| `X-Mobile-Platform`                                    | `POST /mobile/analytics/evts`                                                                                                                                                                     | Events the server emits                                                                                                  |
| ------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| `headless`                                             | Body must be a JSON array. Every event is validated; one invalid event rejects the batch. `source` is `sdk-ios` or `sdk-android` from `X-Device-OS` or `userAgent`, else `sdk-app-{brands\|tcf}`. | Attributed to a headless app, with the same `source` rules.                                                              |
| `ios`, `android`                                       | Treated as Axeptio native SDK traffic: forwarded without validation, `source` is `sdk-app-native-{ios\|android}-{brands\|tcf}`.                                                                   | Attributed to the Axeptio native SDK.                                                                                    |
| Any other value (`react-native`, `flutter`, …) or none | Not validated. `source` is forwarded as your app sent it, and `metadata.request.mobilePlatform` is `null`.                                                                                        | `cookies:loaded` and `cookies:open` are attributed to a headless app. The consent outcome is emitted without a `source`. |

The `headers` block in the consent body is stored as metadata only. It does not replace the HTTP header. Details: [Events: Source attribution](../api-reference/events.md#source-attribution).

## Events

Send analytics events to `POST /mobile/analytics/evts`. Each request needs these headers:

- `Authorization: Bearer <BEARER_TOKEN>`
- `Content-Type: application/json`
- `X-Mobile-Platform: headless`

The body is a JSON array of 1 to 100 events, and must be 100 KB or smaller. Each event needs `type`, `token`, `domain`, `config.identifier`, `preferences` (with `enabled` and `disabled` arrays), `userAgent`, `pathname` and `referrer`. Use `referrer: null` for apps.

Event types accepted by the headless endpoint:

| Type                                            | Sent when                            |
| ----------------------------------------------- | ------------------------------------ |
| `app:open`                                      | The app comes to the foreground      |
| `app:close`                                     | The app goes to the background       |
| `cookies:loaded`                                | After `app:open`, once per session   |
| `cookies:open`                                  | The consent screen is shown          |
| `cookies:close`                                 | The consent screen is closed         |
| `cookies:vendors:toggle:on` / `off`             | One vendor switch changes            |
| `cookies:vendors:toggleall:on` / `off`          | The master switch changes            |
| `cookies:consent:accept` / `reject` / `partial` | The user confirms a choice           |
| `app_att_authorized` / `app_att_denied`         | The App Tracking Transparency answer |

Do not send the Google Consent Mode toggle events, or `cookies:consent:auto-accept` and `cookies:expiration:change`. The endpoint does not accept them.

```sh
curl -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  -d '[{
    "type": "app:open",
    "token": "<CONSENT_TOKEN>",
    "domain": "com.example.app",
    "config": { "identifier": "<CONFIG_ID>" },
    "preferences": { "enabled": [], "disabled": [] },
    "userAgent": "ExampleApp/1.0",
    "pathname": "/",
    "referrer": null
  }]'
```

Axeptio sets the `projectId` and `source` fields on the server. Do not send them. Send events only where your privacy policy and the user's consent allow it. See [Events](../api-reference/events.md).

### Server-side events

When Axeptio turns on server-side events for your project, the API records `cookies:loaded`, the consent outcomes and `cookies:open` itself and drops your copies. Send `X-Axeptio-Token` on the configuration call for `cookies:loaded`. Details: [Server-emitted events](../api-reference/events.md#server-emitted-events).

### Google Consent Mode v2

Show the `screens.googleConsentMode` step, send its four signals with the consent, and forward them to your Google SDK yourself. Details: [Google Consent Mode step](../ui/screens.md#google-consent-mode-step).

## React Native

The [React Native guide](./react-native.md) walks through the example app in `examples/react-native/`. It covers the same six steps, secure storage and retries.

React Native SDK 2.x is LTS at its last version and deprecated below it. It relies on the legacy native SDKs. Move to the headless API. See [Legacy SDKs](./legacy-sdks.md).

## Flutter

Flutter apps call the headless API with the `http` or `dio` package, following the same steps as above. Store the bearer token with `flutter_secure_storage` or on your backend. Send the same headers and JSON bodies shown in this guide.

The Axeptio repository has no Flutter sample. Test each call on staging first.

Axeptio also ships the [Flutter SDK](https://github.com/axeptio/flutter-sdk). Version 3.x is LTS at its last version: it shows the consent screens in a Flutter WebView, with no native SDK, and your app writes no API call. Version 2.x is deprecated: it relies on the legacy native SDKs. See [Legacy SDKs](./legacy-sdks.md).

## Unity

Axeptio ships no Unity package. A Unity game can reach Axeptio in two ways:

- Call the headless API from C# and build the screens in Unity. This is the path described here.
- Wrap the native SDKs as Unity native plugins. This needs native code on each platform and is not covered here. Ask Axeptio before starting a bridge.

For the headless path:

- Use `UnityWebRequest` for the calls. Follow the steps in [Initialise](#initialise), [Show consent](#show-consent) and [Events](#events).
- Use Newtonsoft JSON (`com.unity.nuget.newtonsoft-json`) for the bodies. `JsonUtility` cannot read dictionaries such as `preferences.vendors`.
- Keep the consent token in secure storage, not in `PlayerPrefs` alone.
- Forward Google Consent Mode signals with the Firebase Unity SDK, if you use it.

Unity has no SDK-level verification here. The approach is built from the headless API and Unity's documented HTTP tools, not from a tested Axeptio sample. Test each call on staging on every target platform before release.

## Accessibility

You build the screens, so you own WCAG 2.2 AA in every stack: screen-reader labels, focus order, contrast, text scaling and target size. See [Accessibility](../ui/accessibility.md).

## Reference

| Topic                       | Page                                                                                   |
| --------------------------- | -------------------------------------------------------------------------------------- |
| Endpoints and errors        | [API overview](../api-reference/overview.md)                                           |
| Consent payload             | [Consent model](../getting-started/consent-model.md)                                   |
| Events                      | [Events](../api-reference/events.md)                                                   |
| Geolocation                 | [Geolocation](../api-reference/geolocation.md)                                         |
| IAB TCF                     | [TCF](../api-reference/tcf.md)                                                         |
| Web views                   | [Sharing consent with web views](./webview-consent-sharing.md)                         |
| Ask again, clear, languages | [Consent workflow](../getting-started/consent-workflow.md#when-to-ask-again)           |
| Deprecations and sunsets    | [Changelog](../api-reference/changelog.md)                                             |
| Swagger                     | [headless-api.axeptio.tech/mobile/docs](https://headless-api.axeptio.tech/mobile/docs) |

## Troubleshooting

For status codes and what to do, see [Error codes](../api-reference/overview.md#error-codes) and, for events, [Validation errors](../api-reference/events.md#validation-errors). Test every call on `https://staging-api.axeptio.tech` first. Headless-specific cases:

| Symptom                          | Likely cause                                                                         | What to do                                                   |
| -------------------------------- | ------------------------------------------------------------------------------------ | ------------------------------------------------------------ |
| `accept: false` or `404` on read | No consent stored for this token and config                                          | Show the consent screen. This is not an error.               |
| `400` on events                  | `X-Mobile-Platform: headless` missing, or an event type the endpoint does not accept | Send the header, and check the type against the table above. |
| JSON parse error in Unity        | `JsonUtility` cannot read dictionaries                                               | Use Newtonsoft JSON.                                         |
