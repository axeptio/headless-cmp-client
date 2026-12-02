# Integration Lifecycle

This page walks through the complete flow from getting your credentials to submitting and retrieving consent. Think of it as the recipe: each step builds on the previous one, and each endpoint call returns something the next step needs.

Before starting, make sure you have your credentials: [Get your credentials](./credentials.md).

## The six-step flow

```text
1. Authenticate        ← Validate your API token
2. Fetch configuration ← Get your default configId
3. Fetch vendors       ← Get the vendor list for your UI
4. Generate user token ← Get one token per user/device
5. Submit consent      ← Send the user's choices
6. Read consent back   ← Verify what you stored
```

Each step is idempotent or can be repeated (e.g. you can fetch vendors once and cache them, or fetch on every app launch). Only step 5 (submit consent) has side effects (creates a new consent record).

## Step 1: Authenticate

**Purpose**: Validate that your API token works before building integration code.

**Endpoint**: `GET /mobile/auth/me`

**What you need**: Your Bearer token (from [Credentials](./credentials.md))

**cURL example**:

```bash
curl https://headless-api.axeptio.tech/mobile/auth/me \
  -H "Authorization: Bearer YOUR_API_TOKEN"
```

**Response**:

```json
{
  "projectId": "507f1f77bcf86cd799439011",
  "tier": "pro",
  "authorized": true,
  "timestamp": "2025-06-01T12:00:00.000Z"
}
```

**What to check**: The `authorized` field is `true`. If it's `false` or missing, your token is invalid.

**What you get for step 2**: The `projectId` from the response (confirms it matches your credentials).

---

## Step 2: Fetch configuration

**Purpose**: Get the list of configurations in your project and identify the default one.

**Endpoint**: `GET /mobile/configurations/{projectId}`

**What you need**: Your `projectId` (from step 1) and Bearer token

**cURL example**:

```bash
curl https://headless-api.axeptio.tech/mobile/configurations/507f1f77bcf86cd799439011 \
  -H "Authorization: Bearer YOUR_API_TOKEN"
```

**Response**:

```json
{
  "projectId": "507f1f77bcf86cd799439011",
  "primaryColor": "#013974",
  "isDomainRestrictionEnabled": false,
  "verifiedDomains": [],
  "configurations": [
    {
      "identifier": "6859079473219bcbb8435079",
      "name": "en-gb-config",
      "title": "Cookie Preferences",
      "language": "en",
      "country": "GB",
      "flowType": "brands",
      "policyUrl": null,
      "cookieStatementUrl": null,
      "isDefault": true
    },
    {
      "identifier": "68c3c4fc2118dc73fbe8c84a",
      "name": "fr-fr-config",
      "title": "Préférences relatives aux cookies",
      "language": "fr",
      "country": "FR",
      "flowType": "brands",
      "policyUrl": null,
      "cookieStatementUrl": null,
      "isDefault": false
    }
  ],
  "defaultConfigId": "6859079473219bcbb8435079",
  "screens": {
    "att": { "background": ["#E9CBFF", "#FFCCCD"], "media": null, "title": "…", "description": "…" },
    "permissions": { "background": ["#FFF8CC", "#CCF6FF"], "media": null, "title": "…", "description": "…" }
  }
}
```

**What to check**: The response contains at least one configuration. Use the `defaultConfigId` for the next steps (or pick a specific configuration by its `identifier` if you want to support multiple languages/regions).

**What you get for step 3**: The `defaultConfigId` (or your chosen `configId`).

---

## Step 3: Fetch vendors

**Purpose**: Get the list of vendors (ad networks, analytics, etc.) so you can render them in your UI.

**Endpoint**: `GET /mobile/vendors/{projectId}`

**What you need**: Your `projectId` (from step 1) and Bearer token

**cURL example**:

```bash
curl https://headless-api.axeptio.tech/mobile/vendors/507f1f77bcf86cd799439011 \
  -H "Authorization: Bearer YOUR_API_TOKEN"
```

**Response**:

```json
{
  "projectId": "507f1f77bcf86cd799439011",
  "vendors": [
    {
      "id": "674475bd56e4d7163746ace3",
      "name": "google_analytics",
      "title": "Google Analytics",
      "description": "Measures website usage",
      "category": "analytics",
      "type": "analytics"
    },
    {
      "id": "62fd02d250c4539d3456e352",
      "name": "facebook_pixel",
      "title": "Facebook Pixel",
      "description": "Enables ads and analytics on Facebook",
      "category": "advertising",
      "type": "advertising"
    }
  ],
  "totalVendors": 2,
  "categories": ["analytics", "advertising", "functional"],
  "fetchedAt": "2025-06-01T12:00:00.000Z"
}
```

**What to check**: The response contains vendors. Build your UI with a toggle per vendor, keyed on the vendor's `name` slug — that is the key the consent payload expects, not `id`.

**What you get for step 4**: The vendor list (cache it or use it to validate user choices in step 5).

**Note**: This step is optional if you're using a pre-built UI. If you're building custom UI, you need this data.

**Multi-region apps**: instead of `defaultConfigId`, call [`GET /mobile/geolocation/{projectId}`](../api-reference/geolocation.md) first. It resolves the visitor's country and the applicable regulation, returns the `configId` to use, and hands you the exact vendors path to call next.

---

## Step 4: Generate a user token

**Purpose**: Create a unique identifier for this user's consent record.

**Endpoint**: `GET /mobile/token`

**What you need**: Bearer token only

**cURL example**:

```bash
curl https://headless-api.axeptio.tech/mobile/token \
  -H "Authorization: Bearer YOUR_API_TOKEN"
```

**Response**:

```json
{
  "token": "flfvv6d974b9jxwd",
  "projectId": "507f1f77bcf86cd799439011",
  "timestamp": "2025-06-01T12:00:00.000Z"
}
```

**What to check**: The response contains a `token` (16-character lowercase alphanumeric string).

**Important**:

- Generate one token per user (or per device in a mobile app)
- Tokens do not expire
- Store the token in secure storage (iOS Keychain, Android Keystore) so you can reuse it for future consent submissions
- Do not generate a new token every time the user updates their preferences; reuse the same one

**What you get for step 5**: The user `token`.

---

## Step 5: Submit consent

**Purpose**: Record the user's consent choices.

**Endpoint**: `POST /mobile/consents/{projectId}/cookies/{configId}`

**What you need**:

- `projectId` (from step 1)
- `configId` (from step 2)
- User `token` (from step 4)
- Bearer token
- The user's consent choices (which vendors they accept/reject)

**cURL example**:

```bash
curl -X POST https://headless-api.axeptio.tech/mobile/consents/507f1f77bcf86cd799439011/cookies/6859079473219bcbb8435079 \
  -H "Authorization: Bearer YOUR_API_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "accept": false,
    "token": "flfvv6d974b9jxwd",
    "preferences": {
      "vendors": {
        "google_analytics": true,
        "facebook_pixel": false
      }
    }
  }'
```

**Response**:

```json
{
  "consentId": "01a0b37b-3621-7913-bd50-7a37b56816e7",
  "_id": "01a0b37b-3621-7913-bd50-7a37b56816e7",
  "projectId": "507f1f77bcf86cd799439011",
  "createdAt": "2025-06-01T12:05:00.000Z",
  "headers": {
    "ip": "203.0.113.45",
    "country": "GB",
    "userAgent": "..."
  },
  "accept": false,
  "collection": "cookies",
  "identifier": "6859079473219bcbb8435079",
  "token": "flfvv6d974b9jxwd",
  "value": null,
  "preferences": {
    "vendors": {
      "google_analytics": true,
      "facebook_pixel": false
    }
  }
}
```

**What to check**: The response contains a `consentId` and `accept` matches what you submitted.

**Important payload details**: See [Consent Model](./consent-model.md) for the full schema, including optional fields like `googleConsentMode`, `preferences.config`, and the `value` pass-through field.

**What you get for step 6**: Confirmation that the consent was recorded. You now have a `consentId` if you need to reference this record later.

---

## Step 6: Read consent back

**Purpose**: Retrieve a user's consent record to verify what was stored or to audit consent history.

**Endpoint**: `GET /mobile/client/{projectId}/consents/{token}`

**What you need**:

- `projectId` (from step 1)
- User `token` (from step 4)
- Query parameters: `identifier` (your `configId` from step 2) and `service` (the collection type, e.g. `cookies`)
- Bearer token

**cURL example**:

```bash
curl "https://headless-api.axeptio.tech/mobile/client/507f1f77bcf86cd799439011/consents/flfvv6d974b9jxwd?identifier=6859079473219bcbb8435079&service=cookies" \
  -H "Authorization: Bearer YOUR_API_TOKEN"
```

**Response**:

```json
{
  "_id": "01a0b37b-3621-7913-bd50-7a37b56816e7",
  "projectId": "507f1f77bcf86cd799439011",
  "createdAt": "2025-06-01T12:05:00.000Z",
  "timestamp": "2025-06-01T12:05:00.000Z",
  "accept": false,
  "collection": "cookies",
  "identifier": "6859079473219bcbb8435079",
  "token": "flfvv6d974b9jxwd",
  "value": null,
  "headers": { "ip": "203.0.113.45", "country": "GB", "userAgent": "..." },
  "preferences": {
    "vendors": {
      "google_analytics": true,
      "facebook_pixel": false
    }
  }
}
```

**What to check**: The response contains the consent record you submitted in step 5. Verify the `accept` and `preferences` fields match your expectations.

**Important**: Both query parameters (`identifier` and `service`) are required. Without them, the endpoint will not return the expected data.

---

## Optional: Send analytics events

You can also send analytics events to track user interactions (when consent was displayed, accepted, rejected, etc.).

**Endpoint**: `POST /mobile/analytics/evts`

See the [API Reference](../api-reference/overview.md) for details on event types and payload structure.

---

## Typical integration patterns

### Pattern 1: Generate once, reuse forever

1. On app launch, check if the user has a stored token
2. If yes, skip step 4 and go straight to step 5 (submit updated consent)
3. If no, run steps 4–5

This is the most common pattern and avoids generating unnecessary tokens.

### Pattern 2: Offline support

1. Run steps 1–4 when the app has a network connection
2. Store the token locally (secure storage)
3. Queue consent submissions (step 5) locally
4. Sync queued submissions when the network is available again

### Pattern 3: Pre-built UI

If you use one of Axeptio's native SDKs ([Android](../guides/native-android.md) or [iOS](../guides/native-ios.md)) instead of building custom UI, the SDK runs steps 2–6 internally, including the user token. You still need the project, bearer token and configuration from step 1.

---

## Troubleshooting

**Step 1 fails (401 Unauthorized)**

- Check your Bearer token format: `Authorization: Bearer YOUR_API_TOKEN` (note the space)
- Confirm your token is correct in [Credentials](./credentials.md)

**Step 2 or 3 returns empty**

- Confirm your `projectId` is correct
- Confirm you have an active subscription (see [Credentials](./credentials.md))

**Step 5 fails**

- Confirm the `token` value is correct and in the request body (not header)
- Confirm `preferences.vendors` is present and is an object. An empty object is accepted but records no vendor choice, so send every vendor the user saw
- See [Consent Model](./consent-model.md) for the full payload schema

**Step 6 returns `{"accept": false}` or 404**

- No consent is stored for this token and configuration: show the consent screen
- Missing `identifier` or `service` returns 400, not 404
- Confirm the token matches the one from step 4
- Check that you submitted consent for this token in step 5

---

## Next steps

- Understand the consent payload in detail: [Consent Model](./consent-model.md)
- Implement this flow in your app: pick one of the [integration guides](../../README.md#integration-guides)
- Explore Google Consent Mode: [Consent Model: Google Consent Mode v2](./consent-model.md#google-consent-mode-v2)

---

**Related**: [Credentials](./credentials.md) | [Identifiers](./identifiers.md) | [Consent Model](./consent-model.md) | [API Reference](../api-reference/overview.md)
