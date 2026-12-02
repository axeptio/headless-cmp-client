// Consent payload rules shared with the Axeptio web CMP.
// See docs/ui/screens.md, "Buttons and what they send".

// The four Google Consent Mode v2 signals, one switch each on the
// Google Consent Mode step. The web CMP never sends
// functionality_storage, personalization_storage or security_storage.
const GOOGLE_CONSENT_MODE_TYPES = [
  'analytics_storage',
  'ad_storage',
  'ad_user_data',
  'ad_personalization'
];

// Builds the `preferences.googleConsentMode` block from the step's switches.
// A switch the user never touched is denied.
const buildGoogleConsentMode = (switches) => {
  const block = { version: 2 };
  GOOGLE_CONSENT_MODE_TYPES.forEach((type) => {
    block[type] = switches && switches[type] === true ? 'granted' : 'denied';
  });
  return block;
};

// `accept` is true only when every counted choice is on: every vendor and,
// when the block is sent, every Google Consent Mode signal. A partial choice
// is not an accept. Vendors of an `info` step are not counted; this example
// has no steps, so every vendor counts.
const computeAccept = (vendors, googleConsentMode) => {
  const values = Object.values(vendors || {}).map((v) => v === true);
  if (googleConsentMode) {
    GOOGLE_CONSENT_MODE_TYPES.forEach((type) => values.push(googleConsentMode[type] === 'granted'));
  }
  return values.length > 0 && values.every(Boolean);
};

// Whether the configuration shows the Google Consent Mode step: only when
// its `googleConsentMode.display` is `true`. Without the step, send no
// `googleConsentMode` block and count vendors only.
const isGoogleConsentModeShown = (configurationsResponse, configId) => {
  const entries = (configurationsResponse && configurationsResponse.configurations) || [];
  const entry = entries.find((c) => c && c.identifier === configId);
  return Boolean(entry && entry.googleConsentMode && entry.googleConsentMode.display === true);
};

module.exports = {
  GOOGLE_CONSENT_MODE_TYPES,
  buildGoogleConsentMode,
  computeAccept,
  isGoogleConsentModeShown
};
