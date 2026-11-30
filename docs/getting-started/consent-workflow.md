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

| Status | Meaning                                           | What the app does                                                                                |
| ------ | ------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `200`  | A record exists for this token and configuration  | Apply `preferences`. If `identifier` differs from the current `configId`, show the screens again |
| `200`  | Body is only `{"accept": false}`: no consent yet  | Show the screens                                                                                 |
| `404`  | No consent yet for this token and configuration   | Show the screens. Treat it like `{"accept": false}`                                              |
| `400`  | `service` or `identifier` is missing              | Fix the request. Both parameters are required                                                    |
| `403`  | The token belongs to another project              | Keep the cache, and check the project ID and token with Axeptio                                  |
| `401`  | The bearer token is missing, malformed or revoked | Keep the cache, and check the token with Axeptio                                                 |
| `429`  | Rate limit reached                                | Keep the cache, and retry after `Retry-After`                                                    |

When the read fails with a network error and you have a cached choice, apply the cache. When you have neither a cache nor a record, show the screens.

## 3. Show the screens

Show the screens when the read finds no consent (`{"accept": false}` with no `preferences`, or `404`), when the `configId` changes, or when the user opens "Manage consent". The screen content, buttons and what each button sends are in [Screens](../ui/screens.md). Make the consent UI accessible: see [Accessibility](../ui/accessibility.md).

## 4. Submit the choice

```bash
curl -X POST https://staging-api.axeptio.tech/mobile/consents/<PROJECT_ID>/cookies/<CONFIG_ID> \
  -H "Authorization: Bearer <BEARER_TOKEN>" \
  -H "Content-Type: application/json" \
  -d '{
    "accept": true,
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
        "ad_personalization": "denied",
        "functionality_storage": "granted",
        "personalization_storage": "denied",
        "security_storage": "granted"
      }
    }
  }'
```

Vendor keys are the vendor `name` slug, not the `id`. Send all seven Google Consent Mode v2 signals inside `preferences`. The full schema is in [Consent model](./consent-model.md).

A `2xx` response means the choice is stored. Apply it locally at once. If the request fails because you are offline, or the response is `429` or `5xx`, queue it and retry with back-off. Do not ask the user again because a request failed.

## 5. Keep the cache in step

After a `200`, store `{ token, configId, collection, accept, preferences, createdAt }` on the device, and apply that next launch before any network call. On each launch, read the server record in the background. The server wins when they differ, for example after a choice on another device.

## Share consent with web views

If the app opens Axeptio-protected web pages, append the consent token to the URL as `?axeptio_token=<CONSENT_TOKEN>`. The web widget then reads the stored choice and stays hidden. The token must be the one from `GET /mobile/token`, the consent must be submitted to production, and the `cookies` collection and `configId` must match the page. Never put the bearer token in a URL. Details: [Sharing consent with web views](../guides/webview-consent-sharing.md).

## Server-side events

When the project has the `serverEvents` option enabled, Axeptio records the consent events for you. Ask Axeptio to enable it. Available on recent API versions.

- **After a successful consent submission** (`2xx`), the server emits `cookies:consent:accept`, `cookies:consent:reject` or `cookies:consent:partial`, based on the saved choices. A retried submission with the same token and body within 60 seconds is recorded once.
- **When a consent read returns `404`** from a headless client, the server emits `cookies:open`. It is emitted once per visitor, configuration and deployment every 30 minutes. Native SDK traffic sends its own events.

If you already send these events and the project has `serverEvents` enabled, the server drops your copies. Stop sending them. Client-side analytics events remain available: see [Analytics events](../api-reference/events.md).

## Verify on staging

Run these requests against `staging-api.axeptio.tech` with a fresh token. Expected status codes are in the table.

1. `GET /mobile/auth/me`: expect `200`.
2. `GET /mobile/configurations/<PROJECT_ID>`: expect `200`.
3. `GET /mobile/client/<PROJECT_ID>/consents/<NEW_TOKEN>?service=cookies&identifier=<CONFIG_ID>`: expect `200` with `{"accept": false}` (no consent yet).
4. `POST /mobile/consents/<PROJECT_ID>/cookies/<CONFIG_ID>`: expect `200`.
5. `GET /mobile/client/<PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>`: expect `200`.
6. `GET /mobile/client/<OTHER_PROJECT_ID>/consents/<CONSENT_TOKEN>?service=cookies&identifier=<CONFIG_ID>`: expect `403`.

Replace the placeholders with your values. Use `<NEW_TOKEN>` from `GET /mobile/token`, and reuse that token for the POST and the read-back.

---

**Related**: [Onboarding](./onboarding.md) | [Integration lifecycle](./integration-lifecycle.md) | [Consent model](./consent-model.md) | [Screens](../ui/screens.md) | [Accessibility](../ui/accessibility.md) | [API Reference](../api-reference/overview.md)
