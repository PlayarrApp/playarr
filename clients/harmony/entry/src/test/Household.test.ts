import { test } from 'node:test';
import assert from 'node:assert/strict';
import { formatHouseholdUntil, householdAppliesToRoute } from '../main/ets/core/Household';

test('the end of a block reads as a local date and time, never as the raw ISO text', () => {
  const zone = process.env.TZ;
  process.env.TZ = 'Asia/Bangkok';
  try {
    const text = formatHouseholdUntil('2026-01-01T18:00:00Z', 'en');
    assert.ok(text !== null);
    assert.match(text, /Fri.*2 January/);
    assert.match(text, /01:00/);
    assert.doesNotMatch(text, /T18|Z$/);
    assert.ok(formatHouseholdUntil('2026-01-01T18:00:00Z', 'th') !== text);
  } finally {
    if (zone === undefined) {
      delete process.env.TZ;
    } else {
      process.env.TZ = zone;
    }
  }
});

test('a missing or invalid block end gives no text', () => {
  assert.equal(formatHouseholdUntil(null, 'en'), null);
  assert.equal(formatHouseholdUntil('', 'en'), null);
  assert.equal(formatHouseholdUntil('tomorrow', 'en'), null);
});

test('the household screens never cover the way to another profile', () => {
  for (const route of ['', 'Profiles', 'Pairing', 'ServerSetup']) {
    assert.equal(householdAppliesToRoute(route), false, route);
  }
  for (const route of ['Home', 'Player', 'Settings']) {
    assert.equal(householdAppliesToRoute(route), true, route);
  }
});
