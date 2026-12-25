import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  emptyMiniPlayerSnapshot,
  enterMiniPlayerFullscreen,
  formatMiniPlayerTime,
  handleMiniPlayerPlaybackEnded,
  handleMiniPlayerPlaybackError,
  miniPlayerProgressRatio,
  minimiseMiniPlayer,
  restoreMiniPlayer,
  shouldShowMiniPlayer,
  stopMiniPlayer,
  updateMiniPlayerPhase,
  updateMiniPlayerProgress,
  updateMiniPlayerTitle,
} from '../main/ets/core/MiniPlayer';

test('starts idle with mini-player hidden', () => {
  const state = emptyMiniPlayerSnapshot();
  assert.equal(state.mode, 'idle');
  assert.equal(shouldShowMiniPlayer(state), false);
});

test('entering fullscreen and minimising keeps playback alive and shows overlay', () => {
  let state = emptyMiniPlayerSnapshot();
  state = enterMiniPlayerFullscreen(state, {
    mediaFileId: 'mf-1',
    workId: 'w-1',
    title: 'Test Movie A',
  });
  state = updateMiniPlayerPhase(state, 'ready');
  state = updateMiniPlayerProgress(state, 125000, 3600000, true);

  assert.equal(state.mode, 'fullscreen');
  assert.equal(shouldShowMiniPlayer(state), false);

  state = minimiseMiniPlayer(state);
  assert.equal(state.mode, 'minimised');
  assert.equal(shouldShowMiniPlayer(state), true);
  assert.equal(state.mediaFileId, 'mf-1');
  assert.equal(state.title, 'Test Movie A');
  assert.equal(state.positionMs, 125000);
  assert.equal(state.durationMs, 3600000);
  assert.equal(state.isPlaying, true);
});

test('cannot minimise when idle or in error phase', () => {
  const idle = emptyMiniPlayerSnapshot();
  assert.equal(minimiseMiniPlayer(idle).mode, 'idle');

  let errored = enterMiniPlayerFullscreen(idle, {
    mediaFileId: 'mf-2',
    workId: 'w-2',
    title: 'Sample Series 1',
  });
  errored = updateMiniPlayerPhase(errored, 'error');
  assert.equal(minimiseMiniPlayer(errored).mode, 'fullscreen');
  assert.equal(shouldShowMiniPlayer(errored), false);
});

test('progress and title continue updating while browsing in minimised mode', () => {
  let state = enterMiniPlayerFullscreen(emptyMiniPlayerSnapshot(), {
    mediaFileId: 'mf-3',
    workId: 'w-3',
    title: '',
  });
  state = updateMiniPlayerPhase(state, 'ready');
  state = minimiseMiniPlayer(state);
  state = updateMiniPlayerTitle(state, 'Sample Series 1');
  state = updateMiniPlayerProgress(state, 42000, 180000, true);

  assert.equal(state.mode, 'minimised');
  assert.equal(state.title, 'Sample Series 1');
  assert.equal(state.positionMs, 42000);
  assert.equal(state.durationMs, 180000);
  assert.equal(shouldShowMiniPlayer(state), true);
});

test('restoring from minimised returns to fullscreen with progress preserved', () => {
  let state = enterMiniPlayerFullscreen(emptyMiniPlayerSnapshot(), {
    mediaFileId: 'mf-4',
    workId: 'w-4',
    title: 'Test Movie B',
  });
  state = updateMiniPlayerPhase(state, 'ready');
  state = updateMiniPlayerProgress(state, 90000, 600000, true);
  state = minimiseMiniPlayer(state);
  state = restoreMiniPlayer(state);

  assert.equal(state.mode, 'fullscreen');
  assert.equal(shouldShowMiniPlayer(state), false);
  assert.equal(state.mediaFileId, 'mf-4');
  assert.equal(state.positionMs, 90000);
  assert.equal(state.isPlaying, true);
});

test('closing/stopping from minimised clears session and hides overlay', () => {
  let state = enterMiniPlayerFullscreen(emptyMiniPlayerSnapshot(), {
    mediaFileId: 'mf-5',
    workId: 'w-5',
    title: 'Test Movie C',
  });
  state = updateMiniPlayerPhase(state, 'ready');
  state = minimiseMiniPlayer(state);
  assert.equal(shouldShowMiniPlayer(state), true);

  state = stopMiniPlayer();
  assert.equal(state.mode, 'idle');
  assert.equal(state.mediaFileId, '');
  assert.equal(shouldShowMiniPlayer(state), false);
});

test('playback end while minimised clears the mini-player', () => {
  let state = enterMiniPlayerFullscreen(emptyMiniPlayerSnapshot(), {
    mediaFileId: 'mf-6',
    workId: 'w-6',
    title: 'Sample Episode 1',
  });
  state = updateMiniPlayerPhase(state, 'ready');
  state = minimiseMiniPlayer(state);
  state = handleMiniPlayerPlaybackEnded(state);

  assert.equal(state.mode, 'idle');
  assert.equal(shouldShowMiniPlayer(state), false);
});

test('playback error while minimised clears the mini-player', () => {
  let state = enterMiniPlayerFullscreen(emptyMiniPlayerSnapshot(), {
    mediaFileId: 'mf-7',
    workId: 'w-7',
    title: 'Sample Episode 2',
  });
  state = updateMiniPlayerPhase(state, 'ready');
  state = minimiseMiniPlayer(state);
  state = handleMiniPlayerPlaybackError(state);

  assert.equal(state.mode, 'idle');
  assert.equal(shouldShowMiniPlayer(state), false);
});

test('progress ratio clamps cleanly to [0, 1]', () => {
  assert.equal(miniPlayerProgressRatio(0, 0), 0);
  assert.equal(miniPlayerProgressRatio(1000, -1), 0);
  assert.equal(miniPlayerProgressRatio(-500, 1000), 0);
  assert.equal(miniPlayerProgressRatio(500, 1000), 0.5);
  assert.equal(miniPlayerProgressRatio(1500, 1000), 1);
});

test('formats elapsed and total time for mini-player display', () => {
  assert.equal(formatMiniPlayerTime(65000, 185000), '1:05 / 3:05');
  assert.equal(formatMiniPlayerTime(3661000, 7200000), '1:01:01 / 2:00:00');
  assert.equal(formatMiniPlayerTime(12000, 0), '0:12');
});
