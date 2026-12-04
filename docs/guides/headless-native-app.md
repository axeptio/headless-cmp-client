# Native app with its own UI (headless API)

Use this guide when your iOS or Android app draws its own consent screens and calls the Axeptio headless API directly. You do not use an Axeptio SDK.

Your app owns the screens, the storage and the retries. Axeptio provides the configuration, the consent records and the analytics intake.

If you want Axeptio's screens, use the [iOS SDK](./native-ios.md) or the [Android SDK](./native-android.md) instead.

## Versions

This guide covers:

| Component  | Version                                                                                                                                                                                                                                                                               |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Mobile API | 0.28.0. Production runs 0.27.0 until 0.28.0 ships: check `GET /mobile/changelog`. 0.28.0 adds server-side `cookies:open`, `app:open` counted as a page view, `source` inferred from `userAgent`, missing event fields filled from `cookies:loaded`, and `403` on another project's ID |

## Requirements

- An Axeptio project set up for mobile in the back-office. See [Onboarding](../getting-started/onboarding.md).
- A bearer token for the project. See [Credentials](../getting-started/credentials.md).
- A configuration ID (`configId`). Get it from `GET /mobile/configurations/{projectId}`. See [Identifiers](../getting-started/identifiers.md).
- A consent token for each user. Generate it once with `GET /mobile/token`, then store it. See [Identifiers](../getting-started/identifiers.md#user-token-consent-token).
- A staging host for testing: `https://staging-api.axeptio.tech`. Use production `https://headless-api.axeptio.tech` for live data.

Keep the bearer token on your server or in platform secure storage. Never put it in plain text in the app bundle.

| Value         | Where it goes                                 | Secret                                |
| ------------- | --------------------------------------------- | ------------------------------------- |
| Bearer token  | `Authorization: Bearer <BEARER_TOKEN>` header | Yes                                   |
| Consent token | Request bodies and URL paths                  | No, but treat it as a user identifier |
| Project ID    | URL path                                      | No                                    |
| Config ID     | URL path and query                            | No                                    |

## Install

There is no SDK to install. Use the platform HTTP client:

- iOS: `URLSession`.
- Android: any HTTP client, such as OkHttp or Ktor.

Add a JSON encoder and decoder for request and response bodies.

## Initialise

Run these steps once per app launch, in this order:

1. Read the stored consent token. If there is none, call `GET /mobile/token` and store the result.
2. Call `GET /mobile/configurations/<PROJECT_ID>` to get the configuration and its `configId`.
3. Call `GET /mobile/vendors/<PROJECT_ID>/<CONFIG_ID>` to get the vendor list for your consent screen.
4. Call `GET /mobile/client/<PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>` to check for an existing consent.

If step 4 returns `{"accept": false}` with no `preferences`, or `404`, the user has not consented yet. Show your consent screen.

Cache the configuration and vendor list, and use the cache when the device is offline.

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

Build your own screens. Show one switch per vendor, using the vendor `name` values from the vendor list. Give the accept and reject actions equal weight.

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

Send `X-Mobile-Platform: headless` on this call, never `ios` or `android`: those are reserved for the Axeptio native SDKs. See [Platform header](./headless-other.md#platform-header).

Rules for the request body:

- `accept` is a boolean. `token` is the consent token.
- `preferences.vendors`: send every vendor shown, with `true` or `false`. Use vendor `name` values, not IDs.
- The body must be 100 KB or smaller.

Submit again when the user changes a choice. Retry failed submissions with exponential backoff. Keep the pending choice on the device until the server accepts it.

For the full payload, see [Consent model](../getting-started/consent-model.md).

## Read and share consent

Read the stored consent with `GET /mobile/client/<PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>`. The read response returns `_id`, not `consentId`.

Read it again after the user consents, and after each app launch.

To share the consent with a web page in a Custom Tab, `SFSafariViewController` or a WebView, open the page with the same consent token in the `axeptio_token` query parameter. See [WebView consent sharing](./webview-consent-sharing.md). Never put the bearer token in a URL.

### When to ask again

Show the screens again when the consent lifetime has passed, when `askNewConsent` is on and a new vendor appears, or when another configuration is resolved. Keep the same consent token: submit the new choice under it. Rules: [When to ask again](../getting-started/consent-workflow.md#when-to-ask-again).

### Clear consent

There is no delete endpoint: drop the cached consent and the token, then get a new token from `GET /mobile/token`. Steps: [Clear consent](../getting-started/consent-workflow.md#clear-consent).

### Languages

Pick the configuration in the device language, or pass `language` to the geolocation call. Details: [Languages](../getting-started/consent-workflow.md#languages).

## Events

Send analytics events to `POST /mobile/analytics/evts`. Each request needs these headers:

- `Authorization: Bearer <BEARER_TOKEN>`
- `Content-Type: application/json`
- `X-Mobile-Platform: headless`

The body is a JSON array of 1 to 100 events. The body must be 100 KB or smaller.

Each event needs these fields:

| Field         | Value                                                       |
| ------------- | ----------------------------------------------------------- |
| `type`        | One of the event types below                                |
| `token`       | Consent token, 10 to 100 characters                         |
| `domain`      | Your app identifier, for example `com.example.app`          |
| `config`      | Object with `identifier` set to `<CONFIG_ID>`               |
| `preferences` | Object with `enabled` and `disabled` arrays of vendor names |
| `userAgent`   | Your app's user agent string                                |
| `pathname`    | The screen name, or `/`                                     |
| `referrer`    | `null` for native apps                                      |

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

The endpoint does not accept the Google Consent Mode toggle events or the `cookies:consent:auto-accept` and `cookies:expiration:change` events. Do not send them.

Example:

```sh
curl -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  -d '[{
    "type": "cookies:open",
    "token": "<CONSENT_TOKEN>",
    "domain": "com.example.app",
    "config": { "identifier": "<CONFIG_ID>" },
    "preferences": { "enabled": [], "disabled": [] },
    "userAgent": "ExampleApp/1.0 (iOS 17)",
    "pathname": "/",
    "referrer": null
  }]'
```

Axeptio sets the `projectId` and `source` fields on the server. Do not send them.

Send events only where your privacy policy and the user's consent allow it. See [Events](../api-reference/events.md) for the full event reference.

### Server-side events

When Axeptio turns on server-side events for your project, the API records `cookies:loaded`, the consent outcomes and `cookies:open` itself and drops your copies. Send `X-Axeptio-Token` on the configuration call for `cookies:loaded`. Details: [Server-emitted events](../api-reference/events.md#server-emitted-events).

### Google Consent Mode v2

Show the `screens.googleConsentMode` step, send its four signals with the consent, and forward them to your Google SDK yourself. Details: [Google Consent Mode step](../ui/screens.md#google-consent-mode-step).

## Accessibility

You build the screens, so you own WCAG 2.2 AA: VoiceOver and TalkBack labels, focus order, contrast, text scaling and target size. See [Accessibility](../ui/accessibility.md).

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

| Symptom                          | Likely cause                                                                         | What to do                                                                                                                     |
| -------------------------------- | ------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------ |
| `accept: false` or `404` on read | No consent stored for this token and config                                          | Show the consent screen. This is not an error.                                                                                 |
| `400` on events                  | `X-Mobile-Platform: headless` missing, or an event type the endpoint does not accept | Send the header, and check the type against the table above.                                                                   |
| `400` on consent submit          | Missing or malformed field                                                           | Check `accept`, `token` and that `preferences.vendors` is an object. An empty object is accepted but records no vendor choice. |
