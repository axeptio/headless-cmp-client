# Consent workflow

This page describes the flow your app runs for every launch and every user decision. The server record is the source of truth. A local cache lets the app apply consent at once, even offline.

For the endpoint details, see [Integration lifecycle](./integration-lifecycle.md). For the screens, see [Screens](../ui/screens.md).

## The flow

1. **Resolve the configuration.** Call `GET /mobile/configurations/{projectId}` and use `defaultConfigId`, or call `GET /mobile/geolocation/{projectId}` and use its `configId`.
2. **Read the stored consent.** Call `GET /mobile/client/{projectId}/consents/{token}` with `service=cookies` and `identifier={configId}`.
3. **Show the screens** only when no consent is stored for this `configId`. See [Screens](../ui/screens.md).
4. **Submit the choice.** Call `POST /mobile/consents/{projectId}/cookies/{configId}`.
5. **Share the consent with web pages** your app opens. See [Sharing consent with web views](../guides/webview-consent-sharing.md).

## 1. Resolve the configuration

Use the pinned or location approach you chose in [Onboarding](./onboarding.md#2-pick-configurations). Store the `configId` with the consent you submit, so you can detect a configuration change later.

## 2. Read the stored consent

```bash
curl "https://staging-api.axeptio.tech/mobile/client/<PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>" \
  -H "Authorization: Bearer <BEARER_TOKEN>"
```

| Status | Meaning                                                                                             | What the app does                                                                                |
| ------ | --------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `200`  | A record exists for this token and configuration                                                    | Apply `preferences`. If `identifier` differs from the current `configId`, show the screens again |
| `200`  | Body is only `{"accept": false}`: no consent yet                                                    | Show the screens                                                                                 |
| `404`  | No consent yet for this token and configuration                                                     | Show the screens. Treat it like `{"accept": false}`                                              |
| `400`  | `service` or `identifier` is missing                                                                | Fix the request. Both parameters are required                                                    |
| `403`  | The project ID is not the bearer token's project. Mobile API 0.28.0 and later; 0.27.0 answers `200` | Keep the cache, and check the project ID and token with Axeptio                                  |
| `401`  | The bearer token is missing, malformed or revoked                                                   | Keep the cache, and check the token with Axeptio                                                 |
| `429`  | Rate limit reached                                                                                  | Keep the cache, and retry after `Retry-After`                                                    |

When the read fails with a network error and you have a cached choice, apply the cache. When you have neither a cache nor a record, show the screens.

## 3. Show the screens

Show the screens when the read finds no consent (`{"accept": false}` with no `preferences`, or `404`), when the `configId` changes, or when the user opens "Manage consent". The screen content, buttons and what each button sends are in [Screens](../ui/screens.md). Make the consent UI accessible: see [Accessibility](../ui/accessibility.md).

## 4. Submit the choice

```bash
curl -X POST https://staging-api.axeptio.tech/mobile/consents/<PROJECT_ID>/cookies/<CONFIG_ID> \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -d '{
    "accept": false,
    "token": "<CONSENT_TOKEN>",
    "preferences": {
      "vendors": {
        "googletagmanager": true,
        "facebook_pixel": false
      },
      "googleConsentMode": {
        "version": 2,
        "analytics_storage": "granted",
        "ad_storage": "denied",
        "ad_user_data": "denied",
        "ad_personalization": "denied"
      }
    }
  }'
```

Vendor keys are the vendor `name` slug, not the `id`. Send the four Google Consent Mode v2 signals inside `preferences` when the Google Consent Mode step is shown. `accept` is `true` only when every counted choice is on: see [Buttons and what they send](../ui/screens.md#buttons-and-what-they-send). The full schema is in [Consent model](./consent-model.md).

A `2xx` response means the choice is stored. Apply it locally at once. If the request fails because you are offline, or the response is `429` or `5xx`, queue it and retry with back-off. Do not ask the user again because a request failed.

## 5. Keep the cache in step

After a `200`, store `{ token, configId, collection, accept, preferences, createdAt }` on the device, and apply that next launch before any network call. On each launch, read the server record in the background. The server wins when they differ, for example after a choice on another device.

## When to ask again

The API does not decide when to show the screens again: your app does, with the same rules as the Axeptio web CMPs and SDKs. Show the screens again for a user who already consented when one of these is true:

| Reason                                   | Cookies configuration                                                                                                                                                                                                                         | TCF configuration                                     |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| The consent lifetime has passed          | 190 days after the record's `createdAt`                                                                                                                                                                                                       | `expirationTtlDays` days (1 to 190), else 190         |
| The configuration asks for a new consent | `askNewConsent` is `true` and a vendor in the current list has no choice in the stored `preferences.vendors`                                                                                                                                  | `askNewConsent` is `true` and the CMP version changed |
| The user chose Continue without consent  | By `discardConsentExpiration`: `days` after `discardConsentExpirationDays` days; `session` (the default, also when absent or unknown) at the next app session; `sameAsAccept` the consent lifetime. `page` is a web value with no mobile rule | —                                                     |
| Another configuration is resolved        | The `configId` differs from the stored record's `identifier`, for example another language or country                                                                                                                                         | Same                                                  |

`askNewConsent` and `expirationTtlDays` are on each entry of `GET /mobile/configurations/{projectId}`, and are left out when the project does not set them. Without `askNewConsent`, a changed vendor list never asks again, and a removed vendor never counts. The lifetime is fixed when the consent is saved: a later change of `expirationTtlDays` applies to new consents only.

Asking again never needs a new token. Keep the stored consent token, show the screens, and submit the new choice under the same token. This holds for every reason in the table, including a vendor change in the published configuration. A new token per re-ask counts every returning user as a new visitor and breaks the link to their earlier consent.

## Clear consent

There is no endpoint to delete a consent record. The stored record stays on the server as proof of the user's choice. To start over, for example when the user signs out or resets the app:

1. Delete the cached consent and the stored consent token from the device.
2. Call `GET /mobile/token` for a new consent token, and store it.
3. Show the screens: the new token has no consent yet.

To change a choice, do not clear anything: submit again with the same token.

## Languages

The API does not translate. Each configuration has one `language`, and its screen texts are in that language.

- With geolocation, pass the device language: `GET /mobile/geolocation/{projectId}?language=fr`. It breaks ties between configurations that match the user's location. See [Geolocation](../api-reference/geolocation.md).
- With a pinned configuration, pick the entry of `GET /mobile/configurations/{projectId}` whose `language` matches the device language, and fall back to `defaultConfigId`.

A language change resolves another `configId`, so the screens show again: see [When to ask again](#when-to-ask-again). Texts your app adds around the Axeptio content are yours to translate.

## Share consent with web views

If the app opens Axeptio-protected web pages, append the consent token to the URL as `?axeptio_token=<CONSENT_TOKEN>`. The web widget then reads the stored choice and stays hidden. The token must be the one from `GET /mobile/token`, the consent must be submitted to production, and the `cookies` collection and `configId` must match the page. Never put the bearer token in a URL. Details: [Sharing consent with web views](../guides/webview-consent-sharing.md).

## Server-side events

When Axeptio turns on server-side events for your project, the API records `cookies:loaded`, the consent outcomes and `cookies:open` itself and drops the copies your app sends. Details: [Server-emitted events](../api-reference/events.md#server-emitted-events).

## Verify on staging

Run these requests against `staging-api.axeptio.tech` with a fresh token. Expected status codes are in the table.

1. `GET /mobile/auth/me`: expect `200`.
2. `GET /mobile/configurations/<PROJECT_ID>`: expect `200`.
3. `GET /mobile/client/<PROJECT_ID>/consents/<NEW_TOKEN>?service=cookies&identifier=<CONFIG_ID>`: expect `200` with `{"accept": false}` (no consent yet).
4. `POST /mobile/consents/<PROJECT_ID>/cookies/<CONFIG_ID>`: expect `200`.
5. `GET /mobile/client/<PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>`: expect `200`.
6. `GET /mobile/client/<OTHER_PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>`: expect `403` with `error: "forbidden"` on mobile API 0.28.0. 0.27.0 answers `200`.

Replace the placeholders with your values. Use `<NEW_TOKEN>` from `GET /mobile/token`, and reuse that token for the POST and the read-back.

---

**Related**: [Onboarding](./onboarding.md) | [Integration lifecycle](./integration-lifecycle.md) | [Consent model](./consent-model.md) | [Screens](../ui/screens.md) | [Accessibility](../ui/accessibility.md) | [API Reference](../api-reference/overview.md)
