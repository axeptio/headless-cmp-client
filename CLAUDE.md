# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Overview

This is the Axeptio Headless CMP Client repository — public documentation and React Native example for integrating Axeptio's consent management solution. The guide has four integration paths: native Android SDK, native iOS SDK, headless API for native apps, headless API for other stacks (React Native, Flutter, Unity, web views). Every path lists the headless API as its requirement.

## Branch and release flow

- `develop` is the integration branch. Every work pull request targets `develop`.
- `master` holds the published guide: readers and axeptio-skills read it. It changes only through a release pull request from `release/YYYY-MM-DD`, merged with a merge commit. The `Master source guard` check accepts `release/YYYY-MM-DD`, `develop` and `hotfix/<name>` from this repository, and fails any other source.
- `create-release-pr.yml` opens the release pull request every Monday, or by hand, with the changelog and the version bump. `auto-release.yml` then creates the tag, the GitHub Release and the sync-back pull request. Do not edit `CHANGELOG.md`, bump the version or create a tag by hand. See [Release automation](docs/compatibility.md#release-automation).
- After any merge into `master`, merge the sync-back pull request into `develop` with a merge commit. The next release run fails while `develop` is behind `master`.
- `master` stays the default branch, so `blob/master` links show released content only.
- After a release, the guide ref in `docs/compatibility.md` is the release tag `vX.Y.Z`, placed on the release pull request's merge commit on `master`. See [Bump the guide](docs/compatibility.md#bump-the-guide).

## Core Concepts

### Consent Management Platform (CMP)
Axeptio provides a headless consent management solution for GDPR/CCPA compliance. The system manages:
- User consent collection and storage
- Vendor preference management  
- Cookie consent tracking
- Compliance with privacy regulations

### API Architecture
The clients interact with the Axeptio mobile API:
- Base URL: `https://headless-api.axeptio.tech` (Production)
- Staging: `https://staging-api.axeptio.tech`
- Swagger UI: `https://headless-api.axeptio.tech/mobile/docs`
- Main endpoints:
  - `POST /mobile/consents/{clientId}/{collection}/{configId}` - Submit consent
  - `GET /mobile/client/{projectId}/consents/{token}` - Retrieve consent status
  - `GET /mobile/configurations/{projectId}` - Get project configuration
  - `GET /mobile/token` - Generate consent token
  - `GET /mobile/auth/me` - Validate bearer token

## Repository Structure

```text
headless-cmp-client/
├── docs/
│   ├── compatibility.md         # Guide ↔ SDK/API versions, how to bump the guide
│   ├── faq.md                   # Q&A: recurring SDK App questions, linked to the guides
│   ├── api-reference/
│   │   ├── overview.md          # Full endpoint catalog, rate limits, error codes
│   │   ├── events.md            # Analytics events contract, server-emitted events
│   │   ├── geolocation.md       # /mobile/geolocation + /public/geolocation, matching order
│   │   ├── tcf.md               # IAB TCF v2.2 endpoints
│   │   ├── changelog.md         # /mobile/changelog, deprecations and sunsets
│   │   ├── stats.md             # /stats endpoint
│   │   └── terms.md             # Terms & Conditions content, PDF, `terms` collection
│   ├── getting-started/
│   │   ├── onboarding.md        # Provisioning to production go-live
│   │   ├── quick-start.md       # 5-minute integration guide
│   │   ├── consent-workflow.md  # Resolve config, read, show, submit, share
│   │   ├── credentials.md       # Obtaining and validating the API token
│   │   ├── authentication.md    # Bearer tokens, secure storage, error handling
│   │   ├── identifiers.md       # projectId, configId, user token, bearer token
│   │   ├── consent-model.md     # Consent payload and response schema
│   │   └── integration-lifecycle.md  # Six-step flow with cURL per step
│   ├── guides/
│   │   ├── native-android.md    # Axeptio native Android SDK
│   │   ├── native-ios.md        # Axeptio native iOS SDK (ATT gating)
│   │   ├── headless-native-app.md  # Native app, own UI, headless API
│   │   ├── headless-other.md    # React Native, Flutter, Unity, web views
│   │   ├── react-native.md      # Example-app walkthrough, secure storage, retries
│   │   ├── webview-consent-sharing.md  # Share consent via ?axeptio_token=
│   │   └── legacy-sdks.md       # Deprecated SDKs and where to move
│   └── ui/
│       ├── screens.md           # Screen → API fields and button payloads
│       └── accessibility.md     # WCAG 2.2 AA per component
└── examples/
    └── react-native/            # Working Expo demo with consent modal
```

## Development Status

**Current State**: Integration guides for native Android, native iOS, headless native apps and other stacks are published; the React Native example is complete.

- Documentation: onboarding, consent workflow, UI and accessibility, events, API reference, four integration guides
- Examples: `examples/react-native/` — working Expo demo
- Native SDKs: documented in `docs/guides/native-*.md`; SDK sources live in their own repos

## Common Development Tasks

### React Native Example

```bash
cd examples/react-native
npm install
npm start        # Expo dev server
```

### Release Automation

The scripts in `.github/scripts/release/` and `cliff.toml` are shared with axeptio-skills. Keep them identical there, except `bump-version.sh` and its test.

```bash
python3 -m unittest discover -s .github/scripts/release   # needs git-cliff, jq and ssh-keygen
bash .github/scripts/release/test-bump-version.sh
bash scripts/test-master-source-guard.sh
bash scripts/test-workflow-rules.sh
bash scripts/test-workflow-rules-cases.sh
bash scripts/test-changelog-rules.sh                     # needs git-cliff and jq
```

## Key Implementation Requirements

When implementing SDKs, ensure:

1. **Secure Credential Storage**: Use platform-specific secure storage (iOS Keychain, Android Keystore, etc.)
2. **Offline Support**: Queue consent submissions when offline with retry logic
3. **Error Handling**: Comprehensive error management with proper status codes
4. **Background Processing**: Support for consent synchronization in background
5. **Privacy Compliance**: GDPR/CCPA compliant data handling

## API Integration Patterns

All SDKs should implement these core patterns:

1. **Authentication**: Bearer token in Authorization header
2. **Content Type**: application/json for all requests
3. **Error Codes**: 
   - 401: Authentication failed
   - 404: Project not found
   - 429: Rate limited
   - 500+: Server errors
4. **Retry Logic**: Exponential backoff for failed requests
5. **Consent Structure**:
   ```json
   {
     "accept": boolean,
     "preferences": {
       "vendors": {
         "vendor_id": boolean
       }
     },
     "token": "unique_user_id"
   }
   ```

## Related Resources

- API Documentation: https://staging-api.axeptio.tech/mobile/docs/widget
- Support: cmp-support@axeptio.eu
