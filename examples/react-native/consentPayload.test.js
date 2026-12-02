const test = require('node:test');
const assert = require('node:assert/strict');
const {
  GOOGLE_CONSENT_MODE_TYPES,
  buildGoogleConsentMode,
  computeAccept
} = require('./consentPayload');

const randomBool = () => Math.random() < 0.5;
const randomVendors = (n) =>
  Object.fromEntries(Array.from({ length: n }, (_, i) => [`vendor_${i}`, randomBool()]));
const allTrue = (n) => Object.fromEntries(Array.from({ length: n }, (_, i) => [`vendor_${i}`, true]));

test('carries exactly the four Google Consent Mode v2 types plus version', () => {
  assert.deepEqual(GOOGLE_CONSENT_MODE_TYPES, [
    'analytics_storage',
    'ad_storage',
    'ad_user_data',
    'ad_personalization'
  ]);
  const block = buildGoogleConsentMode({});
  assert.deepEqual(Object.keys(block).sort(), ['version', ...GOOGLE_CONSENT_MODE_TYPES].sort());
  assert.equal(block.version, 2);
});

test('a switch the user never touched is denied', () => {
  const block = buildGoogleConsentMode({ ad_storage: true });
  assert.equal(block.ad_storage, 'granted');
  for (const type of ['analytics_storage', 'ad_user_data', 'ad_personalization']) {
    assert.equal(block[type], 'denied');
  }
});

test('never sends functionality, personalization or security storage', () => {
  const block = buildGoogleConsentMode({
    functionality_storage: true,
    personalization_storage: true,
    security_storage: true
  });
  for (const key of ['functionality_storage', 'personalization_storage', 'security_storage']) {
    assert.equal(key in block, false);
  }
});

test('each switch maps to its own signal', () => {
  for (let run = 0; run < 50; run++) {
    const switches = Object.fromEntries(GOOGLE_CONSENT_MODE_TYPES.map(t => [t, randomBool()]));
    const block = buildGoogleConsentMode(switches);
    for (const type of GOOGLE_CONSENT_MODE_TYPES) {
      assert.equal(block[type], switches[type] ? 'granted' : 'denied');
    }
  }
});

test('accept is true only when every vendor and every signal is on', () => {
  const n = 1 + Math.floor(Math.random() * 8);
  const granted = buildGoogleConsentMode(Object.fromEntries(GOOGLE_CONSENT_MODE_TYPES.map(t => [t, true])));
  assert.equal(computeAccept(allTrue(n), granted), true);
  assert.equal(computeAccept(allTrue(n), null), true);
});

test('a partial choice is not an accept', () => {
  for (let run = 0; run < 50; run++) {
    const n = 2 + Math.floor(Math.random() * 8);
    const vendors = allTrue(n);
    vendors[`vendor_${Math.floor(Math.random() * n)}`] = false;
    assert.equal(computeAccept(vendors, null), false);
  }
  const oneDenied = buildGoogleConsentMode({ analytics_storage: true, ad_storage: true, ad_user_data: true });
  assert.equal(computeAccept(allTrue(3), oneDenied), false);
});

test('matches the every-counted-choice rule on random input', () => {
  for (let run = 0; run < 100; run++) {
    const vendors = randomVendors(Math.floor(Math.random() * 6));
    const switches = Object.fromEntries(GOOGLE_CONSENT_MODE_TYPES.map(t => [t, randomBool()]));
    const block = randomBool() ? buildGoogleConsentMode(switches) : null;
    const values = [
      ...Object.values(vendors),
      ...(block ? GOOGLE_CONSENT_MODE_TYPES.map(t => block[t] === 'granted') : [])
    ];
    const expected = values.length > 0 && values.every(Boolean);
    assert.equal(computeAccept(vendors, block), expected);
  }
});

test('nothing to count is not an accept', () => {
  assert.equal(computeAccept({}, null), false);
});

const { isGoogleConsentModeShown } = require('./consentPayload');

test('the Google Consent Mode step shows only when the configuration displays it', () => {
  const ids = Array.from({ length: 1 + Math.floor(Math.random() * 5) }, (_, i) => `cfg${i}`);
  const display = Object.fromEntries(ids.map(id => [id, Math.random() < 0.5]));
  const data = {
    configurations: ids.map(id => ({ identifier: id, googleConsentMode: { display: display[id] } }))
  };
  for (const id of ids) assert.equal(isGoogleConsentModeShown(data, id), display[id]);
});

test('no block, no display flag or an unknown configuration means no step', () => {
  assert.equal(isGoogleConsentModeShown({ configurations: [{ identifier: 'a' }] }, 'a'), false);
  assert.equal(isGoogleConsentModeShown({ configurations: [{ identifier: 'a', googleConsentMode: {} }] }, 'a'), false);
  assert.equal(isGoogleConsentModeShown({ configurations: [] }, 'a'), false);
  assert.equal(isGoogleConsentModeShown(null, 'a'), false);
  assert.equal(
    isGoogleConsentModeShown({ configurations: [{ identifier: 'a', googleConsentMode: { display: 'true' } }] }, 'a'),
    false
  );
});

test('without the step, accept counts vendors only', () => {
  assert.equal(computeAccept(allTrue(3), null), true);
  assert.equal(computeAccept(allTrue(3), buildGoogleConsentMode({})), false);
});
