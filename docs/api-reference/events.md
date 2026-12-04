# Analytics events

`POST /mobile/analytics/evts` receives the consent and interaction events your app sends, validates them when you set `X-Mobile-Platform: headless`, and forwards them to Axeptio analytics. Some events can also be emitted by the server instead of your app. Send events as a JSON array, one batch per request, and never send an event type this page does not list.

> **Planned change:** the API will stop accepting events from headless apps (`X-Mobile-Platform: headless`). The server will emit the headless events itself. Events from the native SDKs are not affected. No date is set; the change will be announced in `GET /mobile/changelog` before it applies.

Staging base URL: `https://staging-api.axeptio.tech`. Production: `https://headless-api.axeptio.tech`.

## Send a batch

```text
POST /mobile/analytics/evts
```

**Headers:**

| Header              | Required              | Values                       | Effect                                                                                                                                             |
| ------------------- | --------------------- | ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Authorization`     | Yes                   | `Bearer <BEARER_TOKEN>`      | Identifies your project. `projectId` is taken from this token, not from the body.                                                                  |
| `Content-Type`      | Yes                   | `application/json`           | Body format.                                                                                                                                       |
| `X-Mobile-Platform` | Yes for headless apps | `headless`, `ios`, `android` | `headless` turns on schema validation and headless enrichment. `ios` and `android` mark native SDK traffic, which is forwarded without validation. |
| `X-Device-OS`       | No                    | `ios`, `android`             | Sets `source` to `sdk-ios` or `sdk-android` for headless batches. Other values are ignored.                                                        |

This endpoint does not read `X-Axeptio-Token`. Send it on `GET /mobile/configurations/{projectId}` and `GET /mobile/geolocation/{projectId}` instead (see [Server-emitted events](#server-emitted-events)).

**Limits:**

- 1 to 100 events per batch.
- 100 KB maximum body size. Larger bodies return `413`.
- `POST` only. Other methods return `405`.
- With `X-Mobile-Platform: headless`, the body must be a JSON array. A single object returns `400`. Without the header, the endpoint also accepts a single event object.
- Rate limit: per project, per minute, set by your tier. See [Rate limits](overview.md#rate-limits).

### Event fields

With `X-Mobile-Platform: headless`, every event must contain the fields below. One invalid event rejects the whole batch.

| Field         | Type             | Rule                                                                                                                                                                                                                                                    |
| ------------- | ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `type`        | string           | One of the types in [Event types](#event-types).                                                                                                                                                                                                        |
| `timestamp`   | string           | ISO 8601 device time of the event. An event dated before the current UTC day is moved to the day the gateway receives it, and the device time is kept in `metadata.clientTimestamp`.                                                                    |
| `token`       | string           | The visitor's consent token, 10 to 100 characters.                                                                                                                                                                                                      |
| `domain`      | string           | Your app's identifier, such as a bundle ID or host. Not empty.                                                                                                                                                                                          |
| `config`      | object           | `identifier` (the configuration ID) is required. `name`, `language`, `consentMode` and `displayMode` are optional. `consentMode` is `opt_in` or `opt_out` (the hyphenated `opt-in` and `opt-out` are also accepted). `displayMode` is `show` or `hide`. |
| `preferences` | object           | `enabled` and `disabled`: arrays of vendor or category slugs.                                                                                                                                                                                           |
| `userAgent`   | string           | Client user agent. Not empty.                                                                                                                                                                                                                           |
| `pathname`    | string           | Screen or route where the event happened. Use `/` when there is no path. Not empty.                                                                                                                                                                     |
| `referrer`    | string or `null` | A full URL, which the gateway reduces to `{"host": "..."}` from mobile API 0.28.0. Use `null` for native apps. An object is rejected.                                                                                                                   |

Optional fields: `deployment` (configuration deployment date, ISO 8601), `geolocation` (`countryCode`, `subdivisionCode`, `isFallback`, `userLanguage`), and `metadata` (sent on `cookies:loaded`). From mobile API 0.28.0, the gateway sets `geolocation.isFallback` itself on every forwarded event, as `GET /mobile/geolocation` would resolve it.

**Gateway repairs (headless only, mobile API 0.28.0 and later):**

On 0.27.0, none of these apply: the events backend rejects a string `referrer`, an event with missing fields returns `validation_error`, and `app:open` is forwarded as sent. Check the version with `GET /mobile/changelog`.

- A string `referrer` becomes `{"host": "..."}`. A value without a host becomes `null`.
- An event missing any of `token`, `domain`, `config`, `preferences`, `userAgent`, `pathname`, `referrer` or `source` takes the missing values from the first `cookies:loaded` event in the same batch. Fields you send are never overwritten. A batch with no `cookies:loaded` is not repaired and returns `validation_error`.
- `app:open` is forwarded as `pageview`, so analytics counts it as a page view.

### Example: send a batch

```bash
curl -i -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  -H "X-Device-OS: ios" \
  -d '[
    {
      "type": "app:open",
      "timestamp": "2026-11-30T12:00:00.000Z",
      "token": "<CONSENT_TOKEN>",
      "domain": "com.example.myapp",
      "config": { "identifier": "<CONFIG_ID>", "language": "fr", "consentMode": "opt_in", "displayMode": "show" },
      "preferences": { "enabled": [], "disabled": [] },
      "userAgent": "MyApp/2.1.0 (iOS 17.0; iPhone)",
      "pathname": "/",
      "referrer": null
    }
  ]'
```

**Expected:** a `2xx` status passed through from the events backend: `204 No Content` (what staging answered on 2026-12-01), or `200 OK` with this body:

```json
{
  "success": true,
  "processed": 1,
  "timestamp": "2026-11-30T12:00:00.000Z",
  "batchId": "...",
  "errors": []
}
```

`processed` counts the events forwarded. Each rejected event is reported in `errors[]` by index.

### Example: send a `consent_accepted` batch to see deprecation headers

`consent_accepted` is a legacy name (see [Legacy names](#legacy-names)). The response carries the deprecation headers.

```bash
curl -i -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  -d '[
    {
      "type": "consent_accepted",
      "token": "<CONSENT_TOKEN>",
      "domain": "com.example.myapp",
      "config": { "identifier": "<CONFIG_ID>" },
      "preferences": { "enabled": ["googletagmanager"], "disabled": [] },
      "userAgent": "MyApp/2.1.0 (iOS 17.0; iPhone)",
      "pathname": "/checkout",
      "referrer": null
    }
  ]'
```

**Expected:** a `2xx` status as above, and these headers:

```text
Deprecation: true
Sunset: Mon, 01 Mar 2027 00:00:00 GMT
Link: </mobile/changelog>; rel="sunset"
X-Api-Changelog: /mobile/changelog
```

### Example: a batch where every event is dropped

If the project has `serverEvents` enabled, client copies of server-emitted events are dropped. A batch made only of them returns `200` without forwarding anything. Send a `cookies:open` batch to a project with `serverEvents` enabled to see it. On a project without `serverEvents`, the same batch is forwarded and returns the usual shape. Dropping a client `cookies:open` needs mobile API 0.28.0. On 0.27.0, it is forwarded.

```bash
curl -i -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  -d '[
    {
      "type": "cookies:open",
      "token": "<CONSENT_TOKEN>",
      "domain": "com.example.myapp",
      "config": { "identifier": "<CONFIG_ID>" },
      "preferences": { "enabled": [], "disabled": [] },
      "userAgent": "MyApp/2.1.0 (iOS 17.0; iPhone)",
      "pathname": "/",
      "referrer": null
    }
  ]'
```

**Expected:** `200 OK` with `{"success": true, "processed": 0, "timestamp": "..."}`. Nothing is forwarded.

## Event types

The app sends these events. "Server" means the gateway can emit the same event itself when `serverEvents` is enabled (see [Server-emitted events](#server-emitted-events)).

| Type                            | Sent by        | When                                         | Purpose                                                                                                                    |
| ------------------------------- | -------------- | -------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `app:open`                      | App            | The app starts or returns to the foreground. | Counted as a page view.                                                                                                    |
| `cookies:loaded`                | App, or server | The configuration has loaded.                | Marks a banner session. Server-emitted when `serverEvents` is on.                                                          |
| `cookies:open`                  | App, or server | The consent UI is shown.                     | Marks that the banner was displayed. From 0.28.0, server-emitted on a consent read that returns `404`, headless apps only. |
| `cookies:vendors:toggle:on`     | App            | A single vendor switch is turned on.         | Vendor-level choice.                                                                                                       |
| `cookies:vendors:toggle:off`    | App            | A single vendor switch is turned off.        | Vendor-level choice.                                                                                                       |
| `cookies:vendors:toggleall:on`  | App            | A step-level "all" switch is turned on.      | Category-level choice.                                                                                                     |
| `cookies:vendors:toggleall:off` | App            | A step-level "all" switch is turned off.     | Category-level choice.                                                                                                     |
| `cookies:consent:accept`        | App, or server | A consent is saved as accepted.              | Outcome. Server-emitted after a successful consent `POST`.                                                                 |
| `cookies:consent:reject`        | App, or server | A consent is saved as rejected.              | Outcome. Server-emitted after a successful consent `POST`.                                                                 |
| `cookies:consent:partial`       | App, or server | A consent is saved with a mix of choices.    | Outcome. Server-emitted after a successful consent `POST`.                                                                 |
| `cookies:close`                 | App            | The consent UI closes.                       | Ends a banner session.                                                                                                     |
| `app:close`                     | App            | The app goes to the background.              | Ends the app session.                                                                                                      |

### Legacy names

These snake_case names are still accepted with `X-Mobile-Platform: headless`. They are forwarded under the name shown.

| Sent as              | Forwarded as                     | Deprecated? | Sunset     |
| -------------------- | -------------------------------- | ----------- | ---------- |
| `page_view`          | `pageview`                       | Yes         | 2027-03-01 |
| `consent_displayed`  | `cookies:open`                   | Yes         | 2027-03-01 |
| `consent_accepted`   | `cookies:consent:accept`         | Yes         | 2027-03-01 |
| `consent_rejected`   | `cookies:consent:reject`         | Yes         | 2027-03-01 |
| `consent_partial`    | `cookies:consent:partial`        | Yes         | 2027-03-01 |
| `settings_opened`    | `settings_opened` (unchanged)    | Yes         | 2027-03-01 |
| `category_toggled`   | `category_toggled` (unchanged)   | Yes         | 2027-03-01 |
| `app_att_authorized` | `app_att_authorized` (unchanged) | No          | None       |
| `app_att_denied`     | `app:att:denied`                 | No          | None       |

Migrate the seven deprecated names to the widget names before 2027-03-01. Replace `settings_opened` with `cookies:open`, and `category_toggled` with the `cookies:vendors:toggle*` events. `app_att_authorized` and `app_att_denied` are not deprecated.

### Event types sent by native SDKs

The iOS and Android SDKs send the types below. The headless endpoint does not accept them: a headless batch containing one returns `400 validation_error`. Native traffic (`X-Mobile-Platform: ios` or `android`) is forwarded without validation.

| Type                                       | Sent by         | Available from          |
| ------------------------------------------ | --------------- | ----------------------- |
| `cookies:consent:auto-accept`              | iOS and Android | SDK release after 1.4.1 |
| `cookies:expiration:change`                | iOS and Android | SDK release after 1.4.1 |
| `cookies:googleconsenttypes:toggle:on`     | iOS and Android | 1.4.1                   |
| `cookies:googleconsenttypes:toggle:off`    | iOS and Android | 1.4.1                   |
| `cookies:googleconsenttypes:toggleall:on`  | iOS and Android | 1.4.1                   |
| `cookies:googleconsenttypes:toggleall:off` | iOS and Android | 1.4.1                   |
| `app:att:authorized`                       | iOS only        | 1.4.1                   |
| `app:att:denied`                           | iOS only        | 1.4.1                   |

For when the native SDKs send these, see the [Android guide](../guides/native-android.md) and the [iOS guide](../guides/native-ios.md).

## Source attribution

The gateway sets `source` on every forwarded event. Your app's value is replaced.

Headless apps (`X-Mobile-Platform: headless`):

1. If OS detection is on, use `X-Device-OS` when it is `ios` or `android`. Otherwise infer the OS from `userAgent`: `android`, `dalvik` or `okhttp` gives `sdk-android`; `iphone`, `ipad`, `ios`, `cfnetwork` or `darwin` gives `sdk-ios`.
2. Otherwise use `sdk-app-tcf` for TCF configurations and `sdk-app-brands` for Brands configurations.

OS detection is controlled by the project flag `headlessOsDetection`, on by default. When Axeptio turns it off, step 2 always applies. `sdk-headless` is never forwarded.

The `userAgent` inference and step 2 need mobile API 0.28.0. On 0.27.0, send `X-Device-OS` on every headless batch.

Native SDKs (`X-Mobile-Platform: ios` or `android`): `sdk-app-native-{ios|android}-{brands|tcf}`, using the flow type of the configuration in `config.identifier`. If that configuration is not in the gateway cache, `source` is forwarded as sent.

Without `X-Mobile-Platform`: `source` is forwarded as sent.

## Validation errors

Errors use this shape:

```json
{
  "error": "validation_error",
  "message": "...",
  "timestamp": "2026-11-30T12:00:00.000Z"
}
```

| Status | `error` code          | When                                                                               | Extra fields                                                          |
| ------ | --------------------- | ---------------------------------------------------------------------------------- | --------------------------------------------------------------------- |
| 400    | `invalid_format`      | Body is not JSON, is not an array, is an empty array, or has more than 100 events. | None                                                                  |
| 400    | `validation_error`    | One or more events fail the headless schema. The whole batch is rejected.          | `details[]` (each has `eventIndex` and `errors`), `allowedEventTypes` |
| 405    | `method_not_allowed`  | Method is not `POST`.                                                              | None                                                                  |
| 413    | `payload_too_large`   | Body is larger than 100 KB.                                                        | None                                                                  |
| 429    | `rate_limit_exceeded` | Project exceeded its per-minute limit for its tier.                                | `Retry-After` header                                                  |

### Example: `invalid_format`

```bash
curl -i -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  -d 'not json'
```

**Expected:** `400`, `"error": "invalid_format"`, message `Request body must be a valid JSON array of events`.

### Example: `validation_error`

The event type `page_view_v2` is not in the allowlist.

```bash
curl -i -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  -d '[
    {
      "type": "page_view_v2",
      "token": "<CONSENT_TOKEN>",
      "domain": "com.example.myapp",
      "config": { "identifier": "<CONFIG_ID>" },
      "preferences": { "enabled": [], "disabled": [] },
      "userAgent": "MyApp/2.1.0 (iOS 17.0; iPhone)",
      "pathname": "/",
      "referrer": null
    }
  ]'
```

**Expected:** `400`, `"error": "validation_error"`, with `details[0].eventIndex` set to `0`, and an `allowedEventTypes` array listing the accepted types.

### Example: `method_not_allowed`

```bash
curl -i -X GET "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>"
```

**Expected:** `405`, `"error": "method_not_allowed"`, and `Access-Control-Allow-Methods: POST, OPTIONS`.

### Example: `payload_too_large`

This sends 102,401 bytes. The size check runs before parsing, so the content does not need to be valid JSON.

```bash
head -c 102401 /dev/zero | tr '\0' 'a' | curl -i -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -H "X-Mobile-Platform: headless" \
  --data-binary @-
```

**Expected:** `413`, `"error": "payload_too_large"`.

### Example: `rate_limit_exceeded`

The limit is per project, per minute, set by your tier. A test-tier token allows 100 requests per minute. This loop sends 120 requests in a row, so it should cross the limit within one minute. Each request is an empty array, which returns `400 invalid_format` until the limit is reached.

```bash
for i in $(seq 1 120); do
  curl -s -o /dev/null -w "%{http_code}\n" -X POST "https://staging-api.axeptio.tech/mobile/analytics/evts" \
    -H "Authorization: Bearer <BEARER_TOKEN>" \
    -H "Content-Type: application/json" \
    -H "X-Mobile-Platform: headless" \
    -d '[]'
done
```

**Expected:** a run of `400` lines, then `429` once the per-minute limit is reached. A `429` body has `"error": "rate_limit_exceeded"` and a `Retry-After` header with the seconds to wait. Back off and retry after that time.

## Deprecation headers

The gateway adds these headers only when the batch contains a type listed below.

| Batch contains                                                                                                                            | `Sunset` header                 |
| ----------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------- |
| Any of `page_view`, `consent_displayed`, `consent_accepted`, `consent_rejected`, `consent_partial`, `settings_opened`, `category_toggled` | `Mon, 01 Mar 2027 00:00:00 GMT` |
| `cookies:loaded`, `cookies:consent:accept`, `cookies:consent:reject` or `cookies:consent:partial`                                         | `Thu, 01 Apr 2027 00:00:00 GMT` |

Every such response also carries `Deprecation: true` and `Link: </mobile/changelog>; rel="sunset"`.

When a batch contains both kinds, only the `2027-04-01` headers are returned. Do not rely on the headers to find the earlier date. Check [`GET /mobile/changelog`](https://headless-api.axeptio.tech/mobile/changelog) for the full list.

## Server-emitted events

Some events can be emitted by the gateway. This is controlled by the project flag `serverEvents`, which is off by default. Contact Axeptio support to enable it for your project.

When `serverEvents` is on:

| Event                                                                         | Emitted by the gateway when                                                                                                                                                                                                                                                       | Limits                                                                                                                |
| ----------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `cookies:loaded`                                                              | A `GET /mobile/configurations/{projectId}` or `GET /mobile/geolocation/{projectId}` call carries a valid `X-Axeptio-Token` and the configuration resolves.                                                                                                                        | Once per token, configuration and deployment every 30 minutes. Without a valid `X-Axeptio-Token`, nothing is emitted. |
| `cookies:consent:accept`, `cookies:consent:reject`, `cookies:consent:partial` | `POST /mobile/consents/{clientId}/{collection}/{configId}` succeeds (`2xx`). The outcome is computed from the saved choices.                                                                                                                                                      | Retries with the same `token` and body within 60 seconds emit once. The response is never delayed or changed.         |
| `cookies:open`                                                                | `GET /mobile/client/{projectId}/consents/{token}?service=cookies&identifier={configId}` returns `404`. Headless apps only. Mobile API 0.28.0 and later. Native SDKs send their own. A no-consent read normally answers `200` with `{"accept": false}`, which does not trigger it. | Once per token, configuration and deployment every 30 minutes. Only for configurations in the gateway cache.          |

**Headers for `cookies:loaded`:** on the configuration and geolocation calls, send `X-Axeptio-Token` (the visitor's token, 10 to 100 characters from `A-Z a-z 0-9 _ . -`), plus `X-SDK-Version` and `X-App-Version` (1 to 64 characters from `A-Z a-z 0-9 . _ + -`). An invalid value is treated as absent. Native SDKs send these headers on the same calls.

**Known limitation:** the gateway counts every vendor in `preferences.vendors` when it computes the outcome, including vendors on an `info` step. A Reject all on a configuration with an `info` step is therefore emitted as `cookies:consent:partial`, where the web CMP reports `reject`.

**Client copies:** when `serverEvents` is on, the gateway drops matching copies from client batches, so the same event is not counted twice.

- A client `cookies:loaded` is dropped when the gateway emitted one for the same token and configuration in the last 30 minutes. Otherwise it is forwarded.
- Client `cookies:consent:accept`, `reject` and `partial` are dropped, along with the legacy `consent_accepted`, `consent_rejected` and `consent_partial`. TCF outcomes are dropped only when `serverEventsTcf` is also on.
- From mobile API 0.28.0, a headless client `cookies:open` is always dropped when `serverEvents` is on. On 0.27.0, it is forwarded. Native SDK `cookies:open` is always forwarded.

The gateway emits the events in the table above on the requests shown. Client copies that duplicate a server-emitted event are dropped, as listed.

## Next steps

- [Overview](overview.md#submit-analytics-events): endpoint summary and rate limits.
- [Consent model](../getting-started/consent-model.md): the consent payload that drives the outcome events.
- [React Native guide](../guides/react-native.md): an end-to-end example that sends these events.
