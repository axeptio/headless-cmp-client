# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Overview

This is the Axeptio Headless CMP Client repository — public documentation and React Native example for integrating Axeptio's consent management solution. The guide has four integration paths: native Android SDK, native iOS SDK, headless API for native apps, headless API for other stacks (React Native, Flutter, Unity, web views). Every path lists the headless API as its requirement.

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
│   │   └── webview-consent-sharing.md  # Share consent via ?axeptio_token=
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

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:ca08a54f -->
## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work
bd close <id>         # Complete work
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `bd prime` for detailed command reference and session close protocol
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

## Session Completion

**When ending a work session**, you MUST complete ALL steps below. Work is NOT complete until `git push` succeeds.

**MANDATORY WORKFLOW:**

1. **File issues for remaining work** - Create issues for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **PUSH TO REMOTE** - This is MANDATORY:
   ```bash
   git pull --rebase
   bd dolt push
   git push
   git status  # MUST show "up to date with origin"
   ```
5. **Clean up** - Clear stashes, prune remote branches
6. **Verify** - All changes committed AND pushed
7. **Hand off** - Provide context for next session

**CRITICAL RULES:**
- Work is NOT complete until `git push` succeeds
- NEVER stop before pushing - that leaves work stranded locally
- NEVER say "ready to push when you are" - YOU must push
- If push fails, resolve and retry until it succeeds
<!-- END BEADS INTEGRATION -->

## Contributor Protocol

Applies only where the `bd` CLI is installed (`command -v bd`) **and** this repo has a `.beads/` directory. If either is missing, ignore this section and use your own task tracking.

Beads standard: `axeptio/.claude` `docs/beads-standard.md`; config `.beads/standard.json`.

- **Work:** `bd ready` / `bd list -a <role>`. Brief = `bd show <id>` + notes; read only named doc sections.
- **Ack:** `bd note <id> "ack <token>"`, then `bd update <id> -s in_progress`. Never `--claim`: the assignee is preset and bd refuses it.
- **File:** one parent (Feature epic or `<prefix>-tech`), one `release:<slug>` (Feature parent's, or `none`), one layer label, `--no-inherit-labels`, `--deps`. Never widen scope.
- **Ask:** the dispatcher session, never the user. No session names in beads or commits.
- **Code:** worktree `git worktree add .worktrees/<x> -b <branch> origin/<dev>`; red-green per criterion; `git commit -S`, `%G?` = `G`; no cloud roles (use `ops-request`).
- **PR:** base dev branch; body Objective/Changes/Verification + `Beads: <id>`; merge-ready = note with evidence + `needs-review` + `--external-ref gh-<PR>`. Humans merge.
- **Done:** `bd close <id>`, `bd dolt push`, `git worktree remove .worktrees/<x>`.
