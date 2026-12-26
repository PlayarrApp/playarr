import { test } from 'node:test';
import assert from 'node:assert/strict';
import { chromeMounted, errorPanelVisible, resolveBack, resolveMinimise, spinnerVisible } from '../main/ets/core/PlayerStage';

test('Play mounts the player chrome directly while loading', () => {
  assert.equal(chromeMounted('loading', false), true);
  assert.equal(spinnerVisible('loading'), true);
  assert.equal(errorPanelVisible('loading'), false);
});

test('only an error replaces the stage', () => {
  assert.equal(errorPanelVisible('error'), true);
  assert.equal(chromeMounted('error', false), false);
  assert.equal(spinnerVisible('ready'), false);
});

test('BACK hides the controls first, then exits', () => {
  assert.equal(resolveBack(true), 'hide-controls');
  assert.equal(resolveBack(false), 'exit');
});

test('minimise needs a negotiated stream; it is ignored while one is on its way', () => {
  assert.equal(resolveMinimise('ready', false, false, true), 'minimise');
  assert.equal(resolveMinimise('loading', false, false, true), 'ignore');
  assert.equal(resolveMinimise('ready', true, false, true), 'ignore');
  assert.equal(resolveMinimise('ready', false, false, false), 'ignore');
  assert.equal(resolveMinimise('error', false, false, true), 'exit');
  assert.equal(resolveMinimise('ready', false, true, false), 'exit');
});
