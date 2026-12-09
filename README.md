# Axeptio Headless CMP — Mobile Integration

Official client documentation and React Native example for the [Axeptio Headless Consent Management Platform](https://www.axeptio.eu).

Axeptio Headless CMP lets you build your own consent UI on top of a privacy-compliant backend — collect, store, and retrieve GDPR/CCPA consent without being locked into a widget.

---

## Integration guides

Start from your app. Every path runs on the headless API, so each guide begins with its
requirements: an Axeptio project, a bearer token and a configuration ID
([onboarding](./docs/getting-started/onboarding.md)).

| Your app                                        | Guide                                                                 |
| ----------------------------------------------- | --------------------------------------------------------------------- |
| Android app, Axeptio native SDK                 | [Native Android](./docs/guides/native-android.md)                     |
| iOS app, Axeptio native SDK                     | [Native iOS](./docs/guides/native-ios.md)                             |
| Native iOS or Android app with your own UI      | [Headless for native apps](./docs/guides/headless-native-app.md)      |
| React Native, Flutter, Unity, web views, others | [Headless for other implementations](./docs/guides/headless-other.md) |

---

## API Reference (Swagger)

| Environment | Swagger UI                                      | OpenAPI JSON                                            |
| ----------- | ----------------------------------------------- | ------------------------------------------------------- |
| Production  | <https://headless-api.axeptio.tech/mobile/docs> | <https://headless-api.axeptio.tech/mobile/swagger.json> |
| Staging     | <https://staging-api.axeptio.tech/mobile/docs>  | <https://staging-api.axeptio.tech/mobile/swagger.json>  |

Widget API spec: <https://staging-api.axeptio.tech/mobile/swagger/widget.json>

---

## Endpoint Catalog

Every endpoint in the table below requires `Authorization: Bearer YOUR_API_TOKEN`, except
`/public/geolocation/{projectId}` and its `.js` settings-snippet variant. The documentation routes
(`/mobile/docs`, `/mobile/swagger.json`), `/mobile/changelog` and `/api/health` are also
unauthenticated.

Base URL: `https://headless-api.axeptio.tech`. Paths are shown in full, including their
`/mobile` or `/public` prefix.

| Method | Path                                                   | Description                                                                                  |
| ------ | ------------------------------------------------------ | -------------------------------------------------------------------------------------------- |
| `POST` | `/mobile/consents/{projectId}/{collection}/{configId}` | Submit a consent record                                                                      |
| `GET`  | `/mobile/client/{projectId}/consents/{token}`          | Retrieve consent status for a user token                                                     |
| `GET`  | `/mobile/configurations/{projectId}`                   | Mobile-optimized project configuration                                                       |
| `GET`  | `/mobile/token`                                        | Generate a secure consent token                                                              |
| `GET`  | `/mobile/auth/me`                                      | Validate bearer token + get project/tier info                                                |
| `GET`  | `/mobile/vendors/{projectId}`                          | All vendors for a project                                                                    |
| `GET`  | `/mobile/vendors/{projectId}/categories`               | Purpose-step categories of the default configuration                                         |
| `GET`  | `/mobile/vendors/{projectId}/{configId}`               | Config-specific vendor list                                                                  |
| `GET`  | `/mobile/vendors/{projectId}/{configId}/categories`    | Purpose-step categories for a configuration                                                  |
| `GET`  | `/mobile/geolocation/{projectId}`                      | Resolve country, regulation and applicable config                                            |
| `GET`  | `/public/geolocation/{projectId}`                      | Same, unauthenticated (`.js` variant returns a GTM settings snippet)                         |
| `GET`  | `/mobile/terms/{projectId}/{configId}`                 | Terms & Conditions content (`/pdf` for the PDF)                                              |
| `POST` | `/mobile/analytics/evts`                               | Submit analytics events, a JSON array of 1 to 100 ([events](./docs/api-reference/events.md)) |
| `GET`  | `/mobile/health`                                       | Service health (Bearer required; use `GET /api/health` unauthenticated)                      |

Collections for consent submission: `cookies` · `processings` · `terms` (alias of `contractsV2`)

An IAB TCF suite (`/mobile/tcf/*`), project statistics (`GET /stats`) and an API changelog
(`GET /mobile/changelog`) are also live: see [TCF](./docs/api-reference/tcf.md),
[Statistics](./docs/api-reference/stats.md) and [Changelog](./docs/api-reference/changelog.md).

---

## Quick Start

```bash
cd examples/react-native
npm install
npm start
```

### Minimal integration (React Native)

```javascript
import { Platform } from 'react-native';

const PROJECT_ID = 'your_project_id';
const API_TOKEN  = 'your_api_token';
const BASE_URL   = 'https://headless-api.axeptio.tech';

// 1. Get a consent token
const { token } = await fetch(`${BASE_URL}/mobile/token`, {
  headers: { Authorization: `Bearer ${API_TOKEN}` }
}).then(r => r.json());

// 2. Fetch configuration to get configId
const { defaultConfigId } = await fetch(`${BASE_URL}/mobile/configurations/${PROJECT_ID}`, {
  headers: { Authorization: `Bearer ${API_TOKEN}` }
}).then(r => r.json());

// 3. Submit consent
await fetch(`${BASE_URL}/mobile/consents/${PROJECT_ID}/cookies/${defaultConfigId}`, {
  method: 'POST',
  headers: {
    Authorization: `Bearer ${API_TOKEN}`,
    'Content-Type': 'application/json',
    'X-Mobile-Platform': 'headless', // never 'ios' or 'android': reserved for the Axeptio native SDKs
    'X-Device-OS': Platform.OS,      // 'ios' or 'android'
  },
  body: JSON.stringify({
    accept: true,
    token,
    // keys are vendor `name` slugs from GET /mobile/vendors/{projectId}
    preferences: { vendors: { google_analytics: true, facebook_pixel: false } },
  }),
});

// 4. Read consent back
const consent = await fetch(
  `${BASE_URL}/mobile/client/${PROJECT_ID}/consents/${token}?identifier=${defaultConfigId}&service=cookies`,
  { headers: { Authorization: `Bearer ${API_TOKEN}` } }
).then(r => r.json());
```

---

## Documentation

| Section                                                             | Description                                                                                    |
| ------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| [Q&A](./docs/faq.md)                                                | Short answers to recurring SDK App questions, each linked to the guide                         |
| [Onboarding](./docs/getting-started/onboarding.md)                  | From project provisioning to production go-live                                                |
| [Quick Start](./docs/getting-started/quick-start.md)                | 5-minute setup guide                                                                           |
| [Consent workflow](./docs/getting-started/consent-workflow.md)      | Resolve configuration, read stored consent, submit, share with web views                       |
| [Authentication](./docs/getting-started/authentication.md)          | Bearer tokens, secure storage, error handling                                                  |
| [API Reference](./docs/api-reference/overview.md)                   | Full endpoint catalog, rate limits, error codes                                                |
| [Geolocation](./docs/api-reference/geolocation.md)                  | Resolve country, regulation and the applicable configuration                                   |
| [Analytics events](./docs/api-reference/events.md)                  | Event types, triggers, payload, server-side events                                             |
| [Consent screens](./docs/ui/screens.md)                             | Each screen mapped to its API fields and button payloads                                       |
| [Accessibility](./docs/ui/accessibility.md)                         | WCAG 2.2 AA requirements per UI component                                                      |
| [Terms & Conditions](./docs/api-reference/terms.md)                 | Fetch published terms content or PDF, and record acceptance                                    |
| [IAB TCF](./docs/api-reference/tcf.md)                              | TCF v2.2 configurations, vendor list, decode and submit                                        |
| [API changelog](./docs/api-reference/changelog.md)                  | What changed in each mobile API version, deprecations and sunset dates                         |
| [Statistics](./docs/api-reference/stats.md)                         | Consent and event statistics for a project                                                     |
| [React Native Guide](./docs/guides/react-native.md)                 | `useConsent` hook, offline queue, Google Consent Mode                                          |
| [WebView Consent Sharing](./docs/guides/webview-consent-sharing.md) | Share consent into a Custom Tab / WebView via `?axeptio_token=` so the web widget stays hidden |
| [Legacy SDKs](./docs/guides/legacy-sdks.md)                         | Deprecated SDKs (React Native 2.x, Flutter 2.x, legacy native SDKs) and where to move          |

---

## Example App

[`examples/react-native/`](./examples/react-native/) — A minimal Expo demo with a custom consent modal, vendor toggles, and direct API integration. No SDK required.

---

## License

MIT — see [LICENSE](./LICENSE).
