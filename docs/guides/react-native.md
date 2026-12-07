# React Native Integration Guide

This guide explains how to integrate the Axeptio Headless CMP API into a React Native or Expo application.

The repo includes a working example app at [`examples/react-native/`](../../examples/react-native/) that demonstrates everything covered here. For the platform-agnostic API flow, see [Integration Lifecycle](../getting-started/integration-lifecycle.md).

---

## Prerequisites

- React Native 0.73+ or Expo SDK 50+
- Node.js 18+
- An API token and project ID (see [Get your credentials](../getting-started/credentials.md))

---

## The example app

The example app is a single-file Expo app (`App.js`) that demonstrates:

- Fetching configuration and vendors from the API
- Rendering a custom consent modal with vendor toggles
- Submitting consent and reading it back
- Switching between staging and production environments
- Generating and managing user tokens

To run it:

```bash
cd examples/react-native
npm install
npm start
```

The app uses these dependencies:

```json
{
  "@react-native-async-storage/async-storage": "2.2.0",
  "expo": "^54.0.22",
  "react": "19.1.0",
  "react-native": "0.81.5",
  "react-native-modal": "^13.0.1"
}
```

The entire implementation lives in `App.js`. There is no separate SDK, no installable package, and no pre-built components. The app is a reference implementation: read it, understand the API calls, then build your own UI.

> The example app is kept in sync with this guide: it keys `preferences.vendors` on the vendor `name` slug, sets `accept` with the web CMP rule (`computeAccept` in `consentPayload.js`), and sends the four Google Consent Mode v2 signals from their own switches inside `preferences`. It lists vendors from `GET /mobile/vendors/{projectId}`, with no steps, so it does not show `info` or `partners` steps.

---

## How the example app calls the API

The example app follows the same six-step flow described in [Integration Lifecycle](../getting-started/integration-lifecycle.md). Here is how each step maps to the code in `App.js`:

### Fetch configuration

On mount, the app calls `fetchConfiguration()` to get the `defaultConfigId`:

```javascript
const response = await fetch(
  `${apiBase}/configurations/${projectId}`,
  {
    headers: {
      'Accept': 'application/json',
      'Authorization': `Bearer ${apiToken}`
    }
  }
);
const data = await response.json();
// data.defaultConfigId is stored in state as configId
```

### Fetch vendors

Also on mount, `fetchVendors()` retrieves the vendor list and builds the consent UI:

```javascript
const response = await fetch(
  `${apiBase}/vendors/${projectId}`,
  {
    headers: {
      'Accept': 'application/json',
      'Authorization': `Bearer ${apiToken}`
    }
  }
);
const vendorData = await response.json();
// vendorData.vendors is an array; the app maps it to toggle switches
```

Each toggle is keyed on the vendor's **`name`** field (e.g. `googletagmanager`) — the slug the
consent store matches on. Do **not** key on `id` (the 24-hex ObjectId) or on the display `title`:
the API will accept and store those keys, but nothing else on the platform will recognise the
user's choices. Use `title`, `description` and `image` for display only.

### Generate a user token

The app calls `fetchToken()` to get a 16-character token from the API:

```javascript
const response = await fetch(
  `${apiBase}/token`,
  {
    headers: {
      'Accept': 'application/json',
      'Authorization': `Bearer ${apiToken}`
    }
  }
);
const data = await response.json();
// data.token is a 16-char lowercase alphanumeric string
```

The token is stored in React state. In a production app, you would store it in secure storage (see [Recommended patterns](#store-tokens-securely) below).

### Submit consent

The `submitConsent()` function builds the payload and posts it:

```javascript
const consent = {
  accept: computeAccept(vendorPreferences, googleConsentMode), // null when the step is not shown
  token: tokenToUse,
  timestamp: new Date().toISOString(),
  headers: {
    'x-app-version': APP_VERSION   // stored as metadata; does not route the request
  },
  preferences: {
    config: {
      language: 'en',
      identifier: currentConfigId
    },
    vendors: vendorPreferences,   // { "googletagmanager": true, ... }
    // Only when the Google Consent Mode step is shown; never send null.
    ...(googleConsentMode ? { googleConsentMode } : {})
  }
};

const response = await fetch(
  `${apiBase}/consents/${projectId}/cookies/${currentConfigId}`,
  {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': `Bearer ${apiToken}`,
      'X-Mobile-Platform': 'headless',
      'X-Device-OS': Platform.OS   // 'ios' or 'android'
    },
    body: JSON.stringify(consent)
  }
);
```

`X-Mobile-Platform` is an HTTP header. Set it to `headless`: `ios` and `android` are reserved for the Axeptio native SDKs, and any other value, such as `react-native`, is not recognised. The header sets the `source` of the outcome event the server emits for this consent. See [Platform header](./headless-other.md#platform-header).

For the full payload schema (required and optional fields), see [Consent Model](../getting-started/consent-model.md).

### Read consent back

The `checkConsentStatus()` function retrieves stored consent. Note both query parameters are required:

```javascript
const response = await fetch(
  `${apiBase}/client/${projectId}/consents/${lastConsentToken}?identifier=${currentConfigId}&service=cookies`,
  {
    headers: {
      'Accept': 'application/json',
      'Authorization': `Bearer ${apiToken}`
    }
  }
);
```

See [Identifiers](../getting-started/identifiers.md#which-endpoint-needs-which-identifiers) for which parameters each endpoint requires.

### Send events

The example app does not send analytics events. To send them, post a JSON array to `POST /mobile/analytics/evts` with these headers:

```javascript
await fetch(`${apiBase}/analytics/evts`, {
  method: 'POST',
  headers: {
    'Authorization': `Bearer ${apiToken}`,
    'Content-Type': 'application/json',
    'X-Mobile-Platform': 'headless',   // turns on validation; one invalid event rejects the batch
    'X-Device-OS': Platform.OS         // sets source to sdk-ios or sdk-android
  },
  body: JSON.stringify([{
    type: 'app:open',
    token: userToken,
    domain: 'com.example.app',
    config: { identifier: currentConfigId },
    preferences: { enabled: [], disabled: [] },
    userAgent: 'ExampleApp/1.0',
    pathname: '/',
    referrer: null
  }])
});
```

Send only the event types the headless endpoint accepts. See [Events](./headless-other.md#events) for the list and [Events API](../api-reference/events.md) for the full contract.

> **Planned change:** the API will stop accepting events from headless apps. The server will emit the headless events itself. No date is set; the change will be announced in `GET /mobile/changelog` before it applies.

---

## Recommended patterns for production

The example app is intentionally simple: everything in one file, tokens in React state, no error recovery. The patterns below are recommendations for production apps. They do not exist in the repo; implement them in your own codebase.

### Store tokens securely

The API token grants full access to your project. In production, store it in the device's secure storage, not in source code or plain AsyncStorage.

Using `react-native-keychain`:

```bash
npm install react-native-keychain
```

`react-native-keychain` is a native module. In an Expo app it needs a [development build](https://docs.expo.dev/develop/development-builds/introduction/), not Expo Go. Version 11 needs React Native 0.82 or later; on an earlier version, install `react-native-keychain@10`. In an Expo app, [`expo-secure-store`](https://docs.expo.dev/versions/latest/sdk/securestore/) is an alternative that also runs in Expo Go.

```javascript
import * as Keychain from 'react-native-keychain';

const SERVICE = 'AxeptioAPI';

// Store the API token
await Keychain.setInternetCredentials(SERVICE, 'api_token', yourApiToken);

// Retrieve it
const credentials = await Keychain.getInternetCredentials(SERVICE);
const apiToken = credentials ? credentials.password : null;

// Clear on logout
await Keychain.resetInternetCredentials(SERVICE);
```

Store the user token (from `GET /mobile/token`) the same way. The user token does not expire, so generate it once per user/device and reuse it. Never give it an expiry, rotate it or regenerate it on a timer: a new token loses the user's stored consent. See [Identifiers](../getting-started/identifiers.md).

When consent is asked again, for example after a vendor change in the published configuration, keep the same token and submit the new choice under it. Only the choices change. See [When to ask again](../getting-started/consent-workflow.md#when-to-ask-again).

### Handle the `accept` field correctly

Set `accept` from the user's actual choice, not from the button they pressed. It is `true` only when every counted choice is on; a partial choice is `false`:

```javascript
const consent = {
  accept: everyCountedChoiceIsOn,  // see Screens: Buttons and what they send
  token: userToken,
  preferences: {
    vendors: vendorPreferences  // { "googletagmanager": true, ... }
  }
};
```

Both `accept: true` and `accept: false` are valid. See [Consent Model: accept](../getting-started/consent-model.md#accept).

### Include Google Consent Mode signals

If you use Google products (Analytics, Ads, Tag Manager), show the Google Consent Mode step and send its four signals inside `preferences` (not at the top level):

```javascript
const consent = {
  accept: false,
  token: userToken,
  preferences: {
    vendors: { googletagmanager: true, google_firebase_analytics: false },
    googleConsentMode: {
      version: 2,
      ad_storage: 'denied',
      analytics_storage: 'granted',
      ad_user_data: 'denied',
      ad_personalization: 'denied'
    }
  }
};
```

The `googleConsentMode` object **must** be inside `preferences`. If placed at the top level of the payload, it is silently ignored by the API. See [Consent Model: Google Consent Mode v2](../getting-started/consent-model.md#google-consent-mode-v2).

### Handle errors and retries

The API can return several error codes. A minimal error handler:

```javascript
async function submitConsentSafely(apiBase, projectId, configId, consent, apiToken) {
  try {
    const response = await fetch(
      `${apiBase}/consents/${projectId}/cookies/${configId}`,
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${apiToken}`
        },
        body: JSON.stringify(consent)
      }
    );

    if (response.ok) return await response.json();

    if (response.status === 401) {
      // Token invalid or expired; prompt for re-authentication
      throw new Error('AUTH_FAILED');
    }
    if (response.status === 429) {
      // Rate limited; retry after the delay
      const retryAfter = response.headers.get('Retry-After') || 60;
      throw new Error(`RATE_LIMITED:${retryAfter}`);
    }
    throw new Error(`HTTP ${response.status}`);
  } catch (error) {
    if (error.message === 'Network request failed') {
      // Device is offline; queue for later
      throw new Error('OFFLINE');
    }
    throw error;
  }
}
```

### Queue consent submissions offline

When the device has no network, store consent locally and replay when connectivity returns. A simple approach using AsyncStorage and NetInfo:

```bash
npm install @react-native-community/netinfo
```

```javascript
import AsyncStorage from '@react-native-async-storage/async-storage';
import NetInfo from '@react-native-community/netinfo';

const QUEUE_KEY = 'axeptio_consent_queue';

// Every read-modify-write of the queue runs through this chain, one at a
// time, so a consent queued during a retry pass is never overwritten.
let queueChain = Promise.resolve();
const withQueue = (task) => {
  const run = queueChain.then(task, task);
  queueChain = run.catch(() => {});
  return run;
};

// Add a consent to the queue
function enqueueConsent(consent, projectId, configId) {
  return withQueue(async () => {
    const raw = await AsyncStorage.getItem(QUEUE_KEY);
    const queue = raw ? JSON.parse(raw) : [];
    queue.push({ consent, projectId, configId, timestamp: Date.now(), retries: 0 });
    await AsyncStorage.setItem(QUEUE_KEY, JSON.stringify(queue));
  });
}

// Back-off: 5 s, 10 s, 20 s ... capped at 10 minutes.
const nextAttemptAt = (retries) => Date.now() + Math.min(5000 * 2 ** retries, 600000);

// Process the queue when online
function processQueue(apiBase, apiToken) {
  return withQueue(async () => {
    const raw = await AsyncStorage.getItem(QUEUE_KEY);
    if (!raw) return;

    const queue = JSON.parse(raw);
    const kept = [];

    for (const item of queue) {
      if (item.nextAttemptAt && item.nextAttemptAt > Date.now()) {
        kept.push(item); // Not due yet.
        continue;
      }
      const retry = () => kept.push({
        ...item,
        retries: item.retries + 1,
        nextAttemptAt: nextAttemptAt(item.retries)
      });
      let response;
      try {
        response = await fetch(
          `${apiBase}/consents/${item.projectId}/cookies/${item.configId}`,
          {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'Authorization': `Bearer ${apiToken}`
            },
            body: JSON.stringify(item.consent)
          }
        );
      } catch {
        retry(); // Offline or network error: keep the item.
        continue;
      }
      // fetch() does not throw on an HTTP error, so check the status.
      if (response.ok) continue; // Stored: drop it from the queue.
      if (response.status === 429 || response.status >= 500) {
        retry(); // Keep it, and wait before the next attempt.
      }
      // Any other 4xx will not succeed on retry: log it and drop it.
    }

    await AsyncStorage.setItem(QUEUE_KEY, JSON.stringify(kept));
  });
}

// Listen for reconnection
NetInfo.addEventListener(state => {
  if (state.isConnected) {
    processQueue(apiBase, apiToken);
  }
});
```

Also call `processQueue` at app start and on a timer, so an item that was not due at the last reconnect is retried while the device stays online.

> **Note**: The `POST /mobile/consents/batch` endpoint listed in Swagger is not implemented. To submit multiple queued consents, call the single-consent endpoint for each one.

---

## What this repo is (and is not)

This repo provides an API and a reference implementation. It is not a packaged SDK. There is no `npm install @axeptio/headless-cmp` or equivalent. You integrate by making HTTP calls to the API endpoints and building your own UI.

If you want a pre-built consent UI instead of building your own, use the Axeptio native SDKs: the [iOS SDK](./native-ios.md) and the [Android SDK](./native-android.md). They are separate products from this headless API. See [Other platforms](./headless-other.md) for guidance on choosing.

---

## Further reading

- [Integration Lifecycle](../getting-started/integration-lifecycle.md): the six-step API flow
- [Consent Model](../getting-started/consent-model.md): payload schema, required/optional fields, validation behavior
- [Identifiers](../getting-started/identifiers.md): projectId, configId, user token, Bearer token
- [API Reference](../api-reference/overview.md): full endpoint catalog, error codes, rate limits
- [Example App README](../../examples/react-native/README.md): running the demo, architecture overview
