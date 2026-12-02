# Accessibility

The consent screens are part of your app. A user who cannot operate them cannot use the app, and a consent they could not read is hard to call informed. The API carries no presentation, so meeting these requirements is your job.

## Target

Meet **WCAG 2.2 level AA** on every consent screen. The European Accessibility Act (Directive (EU) 2019/882) applies to consumer-facing apps. Its harmonised standard, EN 301 549, maps to WCAG 2.1 AA, so WCAG 2.2 AA covers it with margin. In France, also check RGAA. Confirm your own obligations with your legal team.

Each screen is a unit of conformance on its own: the first layer, each purpose step, and the terms view.

## Mobile requirements

| Area             | Requirement                                                                                                                     |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| Screen reader    | Test with VoiceOver on iOS and TalkBack on Android. Every control is announced with its name, role and state                    |
| Focus            | On open, move focus to the banner title. Keep focus inside the modal banner. On close, return focus to where the user was       |
| Focus order      | Title, description, switches, then action buttons                                                                               |
| Target size      | At least 24 x 24 CSS px (WCAG 2.5.8). Use 44 x 44 pt on iOS and 48 x 48 dp on Android for buttons, switches and links           |
| Text size        | Support Dynamic Type and Android font scale up to the largest setting. The banner scrolls, buttons wrap, and no text is clipped |
| Contrast         | Text at 4.5:1 or more, large text at 3:1. Switch tracks, borders and focus rings at 3:1, in light and dark mode                 |
| Not colour alone | On and off must differ by thumb position and a text or icon cue, not only by track colour                                       |
| Reduced motion   | No slide, bounce or shimmer when Reduce Motion is on. Animations over 5 seconds can be paused                                   |
| Orientation      | Works in portrait and landscape. Do not lock the banner to one orientation                                                      |
| Hidden content   | Steps that are not on screen are removed from the accessibility tree, not only moved off-screen or made transparent             |

## Requirements per component

Each component below must pass its checks. Use the platform's native control where one exists, because it gets the role and state for free.

### 1. Consent banner (first layer)

- Modal: content behind the banner is hidden from assistive technology.
- The title is a heading. The picture is decorative and hidden.
- Reject all is reachable at default text size, without scrolling.
- Never close the banner on a backdrop tap without recording a choice.
- At 200% text size, the sheet scrolls and no button is cut off.
- Accessibility language is the configuration's `language`.

### 2. Action buttons (Accept all, Reject all, Save my choices)

- Reject all has the same size, contrast and visual weight as Accept all.
- Each button is at least 44 x 44 pt (iOS) or 48 x 48 dp (Android), with 8 pt or more between targets.
- The visible label is the accessible name, so voice control such as "Tap Reject all" works.
- Text is 4.5:1 contrast. Outline-only buttons keep a 3:1 border.
- Buttons act on release, not on touch-down, so a finger that slides off cancels (WCAG 2.5.2).
- While saving, the buttons stay in place, announce "Saving", and block double taps.

### 3. Purpose step and progress

- Show progress as text, such as "Step 2 of 4", and announce it when the step changes.
- The category title is a heading.
- The category switch is named after the category, for example "Audience statistics, switch, off".
- Optional categories start switched off.
- Focus moves to the new step's title on Next or Back.
- Swiping between steps is optional. Next and Back buttons always exist (WCAG 2.5.1).
- Toggling a switch never advances to the next step (WCAG 3.2.2).

### 4. Vendor row

- The whole row is one accessible element, for example "Meta Pixel, Ad measurement, switch, off". One tap anywhere on the row toggles it.
- Read the vendor `title`, never the `name` slug.
- Hide the logo from assistive technology. Show a letter placeholder when the image fails.
- The row is at least 48 pt or dp high, and grows with text size. The description wraps instead of truncating.
- A "More about this partner" link is a separate target with its own name.

### 5. Switch

- Announced as on or off. The new state is announced after each toggle.
- On and off differ by thumb position and a text or icon cue.
- Track and thumb reach 3:1 contrast against the background, in both themes and in the off state.
- Vendors on read-only steps (`info`, `partners`) have no switch and no "Always on" label, as on the web CMP. Present them as a plain list, not as controls. Do not show a dead switch.

### 6. "Manage consent" entry

- Placed where users expect settings, account or privacy information, and reachable in no more steps than the first banner.
- A plain label, such as "Privacy and cookies", announced as a button or link.
- Opens the purpose steps with the stored choices already set.

### 7. Status and error messages

- Announced as a polite live region or announcement. They do not move focus.
- An icon and text carry the meaning, not colour alone.
- Errors stay until dismissed. Success messages last at least 5 seconds, or longer when a screen reader is running.
- Retry is a real button with a 44 pt target.
- Offline saves say that the choice is saved and will sync later.

### 8. Loading state

- Announce "Loading" once, then "Partner list loaded". Do not announce each skeleton row.
- Skeleton shapes are hidden from assistive technology and cannot take focus.
- No shimmer animation when Reduce Motion is on.
- Accept all and Reject all stay usable while vendor details load.

### 9. Terms view

- Render the terms as real text with headings, not as an image, so they can be read aloud and resized.
- The acceptance checkbox has its full sentence as its label. It starts unchecked.
- If Continue is disabled until the checkbox is ticked, say why in text next to it.
- The PDF link names the file type and size.

### 10. TCF purpose and vendor list

- Only needed for an IAB TCF banner.
- Long lists are searchable and grouped under a heading per purpose. Do not show one flat list of hundreds of switches.
- Consent and the legitimate-interest objection are separate, clearly named controls.
- Use the IAB wording from `/mobile/tcf/texts`. Do not shorten legally required text.
- Vendor counts are text in the label, for example "287 vendors".

## Platform implementation

| Need             | SwiftUI or UIKit                              | Jetpack Compose                                | React Native                                                                                                    |
| ---------------- | --------------------------------------------- | ---------------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| Modal banner     | `accessibilityViewIsModal = true`             | `Dialog` or `ModalBottomSheet`                 | `accessibilityViewIsModal` (iOS); `importantForAccessibility="no-hide-descendants"` on content behind (Android) |
| Heading          | `.accessibilityAddTraits(.isHeader)`          | `Modifier.semantics { heading() }`             | `accessibilityRole="header"`                                                                                    |
| Vendor switch    | `Toggle(vendor.title, isOn:)`                 | `Row(Modifier.toggleable(role = Role.Switch))` | `Switch` with `accessibilityLabel`, or a row with `accessibilityRole="switch"` and `accessibilityState`         |
| Decorative image | `.accessibilityHidden(true)`                  | `contentDescription = null`                    | `accessible={false}`                                                                                            |
| Status message   | `AccessibilityNotification.Announcement`      | `Modifier.semantics { liveRegion = Polite }`   | `AccessibilityInfo.announceForAccessibility()`                                                                  |
| Language         | `accessibilityLanguage`                       | `LocaleSpan` or `AnnotatedString` locale       | `accessibilityLanguage` (iOS)                                                                                   |
| Reduce motion    | `accessibilityReduceMotion` environment value | `Settings.Global.ANIMATOR_DURATION_SCALE`      | `AccessibilityInfo.isReduceMotionEnabled()`                                                                     |

On a WebView, the web rules apply in full: ARIA roles and states, focus management with `dialog`, and no `opacity: 0` for hidden steps. Native components are usually the easier route to conformance.

## Test before release

1. **Screen reader.** Complete accept, reject and customise with VoiceOver or TalkBack, with the screen off. Every control is announced with its name, role and state, and the banner can be closed.
2. **Largest text.** Set Dynamic Type and Android font size to the maximum. All buttons stay visible and reachable.
3. **Other inputs.** A hardware keyboard, iOS Switch Control and Voice Control reach every control.
4. **Automated checks.** Xcode Accessibility Inspector, or `performAccessibilityAudit()` in XCTest on iOS 17 or later. On Android, Accessibility Scanner and Espresso `AccessibilityChecks`. For React Native, an accessibility lint rule such as `eslint-plugin-react-native-a11y`.
5. **Contrast.** Check light and dark mode, including the disabled and focused states.

The example app in [`examples/react-native`](../../examples/react-native/App.js) is a demo of the flow, not an accessibility reference. It sets no accessibility labels, roles or modal focus handling. Apply the tables above rather than copying the demo.

---

**Related**: [Screens](./screens.md) | [Consent workflow](../getting-started/consent-workflow.md) | [React Native guide](../guides/react-native.md)
