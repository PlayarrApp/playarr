import { test } from 'node:test';
import assert from 'node:assert/strict';
import { renegotiationOptions } from '../main/ets/core/PlaybackOptions';

test('a renegotiation keeps the picked quality and audio track', () => {
  assert.deepEqual(renegotiationOptions(70000, 'h264-720p-4mbps', 2), {
    startPositionMs: 70000,
    profile: 'h264-720p-4mbps',
    audioStreamIndex: 2,
  });
});

test('original quality and an unpicked audio track are left to the server', () => {
  assert.deepEqual(renegotiationOptions(0, 'original', null), { startPositionMs: 0 });
  // stream index 0 is a real pick
  assert.deepEqual(renegotiationOptions(5, 'original', 0), { startPositionMs: 5, audioStreamIndex: 0 });
});
