# Screens

The API returns the content and the category structure. You design and render every screen. This page maps each screen to the fields it shows and to the request its buttons send.

The API does not check how your screens look or behave. Compliance with your regulator is your responsibility. See [Accessibility](./accessibility.md) for the requirements each screen must meet.

## Where the content comes from

| Screen                | Source                                                         | Fields to render                                                                        |
| --------------------- | -------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| First layer (welcome) | `GET /mobile/vendors/{projectId}/{configId}/categories`        | `welcomingScreen.topTitle`, `title`, `subtitle`, `description`, `picture`               |
| Purpose steps         | Same response, `categories[]`                                  | `title`, `subtitle`, `description`, `image`, `count`, `vendors[]`, `layout`, `readOnly` |
| Vendor rows           | `GET /mobile/vendors/{projectId}/{configId}`                   | Logo, `title`, `description`, and a switch keyed on `name`                              |
| Terms                 | `GET /mobile/terms/{projectId}/{configId}`, PDF at `/pdf`      | Published terms text, or a PDF link                                                     |
| TCF notice            | `GET /mobile/tcf/configurations/...`, `/tcf/standard-info/...` | `purposes`, `stacks`, `specialFeatures`, `vendors`, `publisherRestrictions`             |
| TCF labels            | `GET /mobile/tcf/texts?lang=xx`                                | Button and UI strings, plus reference texts                                             |

Fetch the vendor list once per launch, or cache it. If it fails to load, show an error. Do not fall back to placeholder vendors.

## Purpose steps: layout and read-only steps

Each entry in `categories[]` is one step. Use these fields to decide how to render it:

- `layout` tells you the step type. Steps with `category` or `soft_consent` layouts list each vendor with a switch.
- `readOnly` is `true` for `info` and `partners` steps. Show the vendors of these steps as a read-only list, with no switch and no "always active" label.
- Skip a step when `count` is `0`.
- Never let the user toggle a read-only vendor.

A vendor on an `info` step is always recorded as `true`, whatever saves the choice, Reject all included. It is not counted for `accept`, so a refusal stays `accept: false`. A vendor on a `partners` step has no switch: Accept all records `true`, Reject all and Save my choices record `false`. The web CMP applies the same rules.

### `hiddenVendors`

The response also carries `hiddenVendors`: vendors that no step lists. Do not render them. Ask Axeptio how your configuration uses them before you submit choices for them.

## Vendor toggles

The toggle must use the vendor's `name` slug as its key, for example `googletagmanager`. Do not use the vendor `id` or its display title as the key. A key that differs from the `name` slug produces a consent that cannot be read back.

A vendor with no `name` is shown with its title, or its `id` if there is no title. Do not send it, because it has no key.

## Buttons and what they send

Every button below submits a consent with `POST /mobile/consents/{projectId}/cookies/{configId}`. These are the only controls that submit consent.

| Button                                  | `accept`                                    | `preferences.vendors`                                          | `preferences.googleConsentMode`                                        |
| --------------------------------------- | ------------------------------------------- | -------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Accept all                              | `true`                                      | Every vendor `true`                                            | The four signals `granted`                                             |
| Reject all, or Continue without consent | `false`                                     | Every vendor `false`, except `info` step vendors: `true`       | The four signals `denied`                                              |
| Save my choices                         | `true` only when every counted choice is on | The user's switches. `info` vendors `true`, `partners` `false` | From the Google Consent Mode step switches. An untouched one: `denied` |

Counted choices are every vendor except those on an `info` step, plus each of the four Google signals when the block is sent. A partial choice is `accept: false`. When `info` step vendors are the only vendors and there is no Google Consent Mode step, only Accept all sends `accept: true`.

Send the four Google Consent Mode v2 signals inside `preferences`, with `version: 2`: `analytics_storage`, `ad_storage`, `ad_user_data` and `ad_personalization`. Send the block only when the configuration shows the Google Consent Mode step. The signals come from that step, never from vendor categories. Leave out `functionality_storage`, `personalization_storage` and `security_storage`: the web CMP and the native SDKs never send them. The API ignores `googleConsentMode` at the top level.

Example payload for Accept all:

```json
{
  "accept": true,
  "token": "<CONSENT_TOKEN>",
  "preferences": {
    "vendors": { "googletagmanager": true, "facebook_pixel": true },
    "googleConsentMode": {
      "version": 2,
      "analytics_storage": "granted",
      "ad_storage": "granted",
      "ad_user_data": "granted",
      "ad_personalization": "granted"
    }
  }
}
```

## Google Consent Mode step

When the configuration enables Google Consent Mode, `screens.googleConsentMode` describes its step. The object is always present in `screens`.

Show the step only when `configurations[].googleConsentMode.display` is `true`. Its `position` sets where: `last` shows it after the last purpose step. Any other value, or none, shows it right after the welcome screen. Show one switch per signal in `parameters[]`, all off until the user acts.

| Field          | Type           | Use                                                                                            |
| -------------- | -------------- | ---------------------------------------------------------------------------------------------- |
| `media`        | string or null | Illustration. `null` means no image                                                            |
| `purpose`      | string         | Short label for the step                                                                       |
| `title`        | string         | Step title, rendered as a heading                                                              |
| `description`  | string         | Explanation text                                                                               |
| `parameters[]` | array          | One entry per purpose: `ad_personalization`, `ad_user_data`, `ad_storage`, `analytics_storage` |

Each `parameters[]` entry has `type`, `title`, `description`, `policyUrl` and `media`. `policyUrl` is always an absolute `https` link. Open it as is, and do not rewrite it.

## Labels, images and layout

Mobile API 0.28.0 adds or extends these fields, unless a later version is given. Treat each one as optional and keep your own default. Check `GET /mobile/changelog` for the version that added each field.

From the categories endpoints (`GET /mobile/vendors/{projectId}/{configId}/categories` and `GET /mobile/vendors/{projectId}/categories`), Brands only:

- **Top title.** `welcomingScreen.topTitle` (`string | null`) is shown above the title, as on the web widget. A missing value is the template default in the configuration language. `null` means show nothing. `GET /mobile/tcf/configurations/{projectId}/{configId}` serves it too for a Brands `configId`.
- **Asset URLs.** A Brands illustration set to a back-office asset name is served as an `https` URL in `categories[].image` and `welcomingScreen.picture`. An unknown name still returns `null`.
- **Toggle all switch.** `categories[].showToggleAllSwitch` (`boolean | null`, from 0.29.0) says whether the category shows a switch that turns all its vendors on or off. Show the switch only when it is `true`.
- **Category image size.** `categories[].imageSize` (from 0.29.0) is `small`, `medium` or `large`. When it is absent, use `large`.

From `GET /mobile/configurations/{projectId}`, per configuration:

- **Button labels.** `buttons` holds the labels set in the back office, one key per label, on each `configurations[]` entry. Brands keys include `acceptAll`, `dismiss`, `configure`, `continueWithoutConsent`, `nextStep`, `prevStep` and `toggleAll`. `dismiss` labels Reject all, for example "No, thanks". `continueWithoutConsent` labels the continue-without-consent control. TCF configurations carry `manageCookies`. Show the served label when it is present, and your own label otherwise.
- **Welcome header.** `headerMedia` is an `https` image URL for the top of the welcome screen, with `headerMediaAltText` as its alternative text. `headerMediaType` is always `image`, and is present only with `headerMedia`. Videos are not served yet.
- **Welcome illustration size.** `imageSize` is `small`, `medium` or `large`.
- **Purpose illustrations.** `showPurposeIllustrations` (boolean) says whether the welcome screen shows an illustration next to each purpose. It is omitted when the back office has not set it.
- **Dismiss expiry.** `discardConsentExpiration` is `page`, `session`, `days` or `sameAsAccept`. Any other value is omitted. `discardConsentExpirationDays` is a positive integer, also when the back office stores it as a digit string.
When a welcome setting is absent, apply the back-office default: `true` for `allowOptOut`, `sameWeightForAcceptAndRejectButtons` and `showPurposes`, `false` for `showContinueWithoutConsent`, `top` for `discardConsentPosition` and `session` for `discardConsentExpiration`.

- **Reject all button.** `allowOptOut` `false` hides Reject all on the welcome screen.
- **Continue without consent.** Shown only when `allowOptOut` is `false` and `showContinueWithoutConsent` is `true`. It sends the same consent as Reject all. `discardConsentPosition` places it: `top` (default) above the screen, `inner` inside it, `below_title` under the title. For when to ask again, see [When to ask again](../getting-started/consent-workflow.md#when-to-ask-again).
- **Equal buttons.** `sameWeightForAcceptAndRejectButtons` `true` (the default) gives Accept all the same visual weight as Reject all.
- **Purposes on the welcome screen.** `showPurposes` `true` (the default) lists one row per purpose step that has vendors, plus the Google Consent Mode step. `info` and `partners` steps are never listed. Each row has a switch and opens its step. Once the user changes a switch, Accept all becomes a Confirm button that saves those choices.
- **GPP welcome.** A GPP configuration (`isGpp` is `true`) carries `allowOptOut`, `sameWeightForAcceptAndRejectButtons`, `showPurposes`, `showContinueWithoutConsent` and the `discardConsent*` settings from its `gpp_welcome` step.
- **Brand colour.** `primaryColor` can be 8-digit hex `#RRGGBBAA`, alpha last, when the back office holds an `rgb()`, `rgba()`, `hsl()` or `hsla()` colour. Parse both 6- and 8-digit hex.
- **TCF Google Consent Mode switch.** A TCF configuration's `googleConsentMode` can carry `display` (boolean), as Brands configurations already do.

## Manage consent

Keep a permanent entry point, such as a settings item, that reopens the purpose steps with the stored choices already set. A new submission replaces the previous choice. When a vendor is switched off, stop its SDK, do not only skip starting it on the next launch.

---

**Related**: [Consent workflow](../getting-started/consent-workflow.md) | [Consent model](../getting-started/consent-model.md) | [Accessibility](./accessibility.md) | [API Reference](../api-reference/overview.md)
