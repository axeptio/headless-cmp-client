# Onboarding: from provisioning to go-live

This guide takes you from a provisioned Axeptio project to a live app. It shows who does what, how to check your credentials, how the rate limits apply, and what to test before you switch to production.

Read [Integration lifecycle](./integration-lifecycle.md) for the endpoint-by-endpoint calls, and [Consent workflow](./consent-workflow.md) for the logic your app runs around them.

## Who does what

Axeptio provisions your project, and Axeptio Customer Success issues your bearer tokens. You build the consent experience and go live.

| Step                   | Axeptio                                                         | You                                                      |
| ---------------------- | --------------------------------------------------------------- | -------------------------------------------------------- |
| Provision the project  | Creates the project and enables headless access per environment | Confirm the project has a published cookie configuration |
| Issue the bearer token | Axeptio Customer Success issues one token per environment       | Store it securely in your app config                     |
| Choose configurations  | Sets the default configuration                                  | Resolve by location and language, or pin a `configId`    |
| Build the consent UI   | Nothing to build on your side                                   | Design and render every screen                           |
| Test on staging        | Supports you when something fails                               | Check submit and read-back end to end                    |
| Go live                | Enables production for your project                             | Switch the host and token to production                  |

Your project ID is in the back office: see [Identifiers](./identifiers.md#projectid). Request one bearer token per environment, staging and production, from Axeptio Customer Success. Tokens come from Customer Success only: see [Credentials](./credentials.md#how-to-get-them).

## Hosts

Use the staging host while you build. Switch to production only when your tests pass.

| Environment | Base URL                            |
| ----------- | ----------------------------------- |
| Staging     | `https://staging-api.axeptio.tech`  |
| Production  | `https://headless-api.axeptio.tech` |

`api.axeptio.tech` is a different service. Do not use it for these calls.

## 1. Check your token

Call `GET /mobile/auth/me` at startup or during setup. It confirms the token works and returns the project it belongs to.

```bash
curl https://staging-api.axeptio.tech/mobile/auth/me \
  -H "Authorization: Bearer <BEARER_TOKEN>"
```

Expected result: `200` with `"authorized": true`, the `projectId` of your project, and your `tier`.

| Status | Meaning                                                                     |
| ------ | --------------------------------------------------------------------------- |
| `200`  | Token is valid                                                              |
| `401`  | Token is missing, malformed or revoked. Check the `Bearer` prefix and value |
| `403`  | Token belongs to another project                                            |

Keep the token out of logs and out of URLs. It is revocable, and it counts against your project's rate limit.

## 2. Pick configurations

Choose one approach before you write the configuration logic. Prefer resolution by location and language.

- **By location and language (recommended):** call `GET /mobile/geolocation/{projectId}?language=<device language>`. It returns the user's regulation and the matching `configId`. The native SDKs do this when you set no `configId`: `targetService = AxeptioService.Brands` on Android, `.flowType(.brands)` on iOS.
- **Pinned:** call `GET /mobile/configurations/{projectId}` and use `defaultConfigId`, or the `identifier` of one configuration. The API does not resolve by location or language: your app picks the configuration, for example the one whose `language` matches the device. See [Languages](./consent-workflow.md#languages). Use this when the location does not change the consent flow.

Details: [Fetch project configuration](../api-reference/overview.md#fetch-project-configuration), [Geolocation](../api-reference/geolocation.md).

Axeptio can set your project to require a specific configuration. While that is active, the geolocation call returns `409`. Agree on the approach with Axeptio before you ship.

The API serves only the latest published configuration. You cannot pin a past revision: see [Configuration versions](./identifiers.md#configuration-versions).

### Several regions or languages

Do not pin one `configId` per region or language in your app. Let the API pick it:

1. In the back office, create one configuration per region and language.
2. Set a geolocation fallback configuration, for users that no configuration matches.
3. In the app, pass the device language to the geolocation call, and use `resolvedConfig.configId`.

The first match wins: subdivision, single country, country group, regulation, then the fallback. The language breaks ties. See [How a configuration is chosen](../api-reference/geolocation.md#authenticated-geolocation) and [Languages](./consent-workflow.md#languages).

### iOS and Android apps

The API cannot pick a configuration per operating system. The geolocation `platform` parameter accepts only `mobile` or `web`, and `GET /mobile/configurations/{projectId}` returns the same configurations for every `platform` value. So the iOS app and the Android app of a project resolve the same configuration.

That configuration must list each platform's vendors: every vendor used on iOS or on Android, even one that runs on one platform only. A vendor missing from the configuration is not on the screens, so the user never consents to it: treat it as refused. When `askNewConsent` is on, adding a vendor later asks every user again, on both platforms. See [When to ask again](./consent-workflow.md#when-to-ask-again).

Separate configurations per platform are possible only if each app pins its own `configId`. You then lose the resolution by location and language.

## 3. Plan for rate limits

Your tier sets how many requests your project can make per minute. The limit applies per project, so every client that uses the project's tokens shares it.

| Tier          | Requests per minute |
| ------------- | ------------------- |
| Free and Test | 100                 |
| Pro           | 1,000               |
| Enterprise    | 10,000              |

When you exceed the limit, the API returns `429` with a `Retry-After` header. Wait that many seconds, then retry. Every authenticated `/mobile/*` response includes `X-RateLimit-Limit`, `X-RateLimit-Remaining` and `X-RateLimit-Reset` (epoch milliseconds), so you can track your budget. A `401` carries none of them: authentication runs before the rate limit. Details: [Rate limits](../api-reference/overview.md#rate-limits).

## 4. Test on staging

Run these checks against `staging-api.axeptio.tech` before you go live.

1. The token check passes (`GET /mobile/auth/me` returns `200`).
2. The configuration resolves to a `configId`.
3. A new user token has no stored consent yet.
4. Submitting consent returns `200`, and the read-back returns the same choices.
5. A token used against another project's ID returns `403`.
6. A `429` response makes your app wait for `Retry-After` and then retry.

Request examples for steps 3 to 5 are in [Consent workflow](./consent-workflow.md#verify-on-staging).

## 5. Go live

1. Switch the host to `https://headless-api.axeptio.tech`.
2. Replace the staging token with the production token.
3. Call `GET /mobile/auth/me` and confirm `authorized` is `true`.
4. Submit one consent from a test install, then read it back.
5. Release the app.

Production submissions are real consent records, so use a test install for the first check.

## After go-live

- Watch for updates: native SDK releases on GitHub, and API changes in `GET /mobile/changelog`. See [Get notified of updates](../api-reference/changelog.md#get-notified-of-updates).
- Back off on `429` and `5xx` responses, and queue consent submissions while offline. See [Consent workflow](./consent-workflow.md).

---

**Related**: [Integration lifecycle](./integration-lifecycle.md) | [Consent workflow](./consent-workflow.md) | [Credentials](./credentials.md) | [Authentication](./authentication.md) | [API Reference](../api-reference/overview.md)
