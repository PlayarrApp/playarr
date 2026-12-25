// core/MiniPlayer.ts
//
// Pure state machine and presentation helpers for the minimised corner player
// (matching web's `.player-page.is-minimised` behaviour across page navigation).
// Zero ArkUI, @kit., or @ohos. imports so Tier 0b core unit tests run directly.

import type { PlayerPhase } from './PlayerStage';

export type MiniPlayerMode = 'idle' | 'fullscreen' | 'minimised';

export interface MiniPlayerSession {
  mediaFileId: string;
  workId: string;
  title: string;
  localPath?: string;
}

export interface MiniPlayerSnapshot {
  mode: MiniPlayerMode;
  mediaFileId: string;
  workId: string;
  title: string;
  positionMs: number;
  durationMs: number;
  isPlaying: boolean;
  phase: PlayerPhase;
  localPath: string;
}

/** Returns a cleared, idle snapshot with no active playback session. */
export function emptyMiniPlayerSnapshot(): MiniPlayerSnapshot {
  return {
    mode: 'idle',
    mediaFileId: '',
    workId: '',
    title: '',
    positionMs: 0,
    durationMs: 0,
    isPlaying: false,
    phase: 'loading',
    localPath: '',
  };
}

/** Starts or replaces playback in fullscreen mode for the given session. */
export function enterMiniPlayerFullscreen(
  state: MiniPlayerSnapshot,
  session: MiniPlayerSession
): MiniPlayerSnapshot {
  const localPath: string = session.localPath !== undefined ? session.localPath : '';
  return {
    mode: 'fullscreen',
    mediaFileId: session.mediaFileId,
    workId: session.workId,
    title: session.title,
    positionMs: state.mediaFileId === session.mediaFileId ? state.positionMs : 0,
    durationMs: state.mediaFileId === session.mediaFileId ? state.durationMs : 0,
    isPlaying: state.mediaFileId === session.mediaFileId ? state.isPlaying : false,
    phase: state.mediaFileId === session.mediaFileId ? state.phase : 'loading',
    localPath: localPath,
  };
}

/** Shrinks an active fullscreen session into the corner mini-player. */
export function minimiseMiniPlayer(state: MiniPlayerSnapshot): MiniPlayerSnapshot {
  if (state.mode !== 'fullscreen' || state.mediaFileId.length === 0 || state.phase === 'error') {
    return state;
  }
  return {
    mode: 'minimised',
    mediaFileId: state.mediaFileId,
    workId: state.workId,
    title: state.title,
    positionMs: state.positionMs,
    durationMs: state.durationMs,
    isPlaying: state.isPlaying,
    phase: state.phase,
    localPath: state.localPath,
  };
}

/** Restores a minimised session back to fullscreen playback. */
export function restoreMiniPlayer(state: MiniPlayerSnapshot): MiniPlayerSnapshot {
  if (state.mode !== 'minimised' || state.mediaFileId.length === 0) {
    return state;
  }
  return {
    mode: 'fullscreen',
    mediaFileId: state.mediaFileId,
    workId: state.workId,
    title: state.title,
    positionMs: state.positionMs,
    durationMs: state.durationMs,
    isPlaying: state.isPlaying,
    phase: state.phase,
    localPath: state.localPath,
  };
}

/** Stops playback and clears the mini-player state completely. */
export function stopMiniPlayer(): MiniPlayerSnapshot {
  return emptyMiniPlayerSnapshot();
}

/** Updates title metadata without altering mode or playback counters. */
export function updateMiniPlayerTitle(state: MiniPlayerSnapshot, title: string): MiniPlayerSnapshot {
  if (state.mode === 'idle' || state.mediaFileId.length === 0) {
    return state;
  }
  return {
    mode: state.mode,
    mediaFileId: state.mediaFileId,
    workId: state.workId,
    title: title,
    positionMs: state.positionMs,
    durationMs: state.durationMs,
    isPlaying: state.isPlaying,
    phase: state.phase,
    localPath: state.localPath,
  };
}

/** Updates live position, duration and playing flags without altering mode. */
export function updateMiniPlayerProgress(
  state: MiniPlayerSnapshot,
  positionMs: number,
  durationMs: number,
  isPlaying: boolean
): MiniPlayerSnapshot {
  if (state.mode === 'idle' || state.mediaFileId.length === 0) {
    return state;
  }
  const safePos: number = positionMs > 0 ? positionMs : 0;
  const safeDur: number = durationMs > 0 ? durationMs : 0;
  return {
    mode: state.mode,
    mediaFileId: state.mediaFileId,
    workId: state.workId,
    title: state.title,
    positionMs: safePos,
    durationMs: safeDur,
    isPlaying: isPlaying,
    phase: state.phase,
    localPath: state.localPath,
  };
}

/** Updates player phase. A negotiation/playback error while minimised clears the mini-player. */
export function updateMiniPlayerPhase(
  state: MiniPlayerSnapshot,
  phase: PlayerPhase
): MiniPlayerSnapshot {
  if (state.mode === 'idle' || state.mediaFileId.length === 0) {
    return state;
  }
  if (phase === 'error' && state.mode === 'minimised') {
    return emptyMiniPlayerSnapshot();
  }
  return {
    mode: state.mode,
    mediaFileId: state.mediaFileId,
    workId: state.workId,
    title: state.title,
    positionMs: state.positionMs,
    durationMs: state.durationMs,
    isPlaying: state.isPlaying,
    phase: phase,
    localPath: state.localPath,
  };
}

/** Clears the mini-player when playback ends while minimised. */
export function handleMiniPlayerPlaybackEnded(state: MiniPlayerSnapshot): MiniPlayerSnapshot {
  if (state.mode === 'minimised') {
    return emptyMiniPlayerSnapshot();
  }
  return state;
}

/** Clears the mini-player when a playback error happens while minimised. */
export function handleMiniPlayerPlaybackError(state: MiniPlayerSnapshot): MiniPlayerSnapshot {
  if (state.mode === 'minimised') {
    return emptyMiniPlayerSnapshot();
  }
  return state;
}

/** Whether the floating corner mini-player overlay should be rendered right now. */
export function shouldShowMiniPlayer(state: MiniPlayerSnapshot): boolean {
  return state.mode === 'minimised' && state.mediaFileId.length > 0 && state.phase !== 'error';
}

/** Bounded [0, 1] progress ratio for the mini-player progress track. */
export function miniPlayerProgressRatio(positionMs: number, durationMs: number): number {
  if (durationMs <= 0 || positionMs <= 0) {
    return 0;
  }
  if (positionMs >= durationMs) {
    return 1;
  }
  return positionMs / durationMs;
}

function formatClockSegment(ms: number): string {
  const totalSeconds: number = Math.floor(Math.max(0, ms) / 1000);
  const hours: number = Math.floor(totalSeconds / 3600);
  const minutes: number = Math.floor((totalSeconds % 3600) / 60);
  const seconds: number = totalSeconds % 60;
  const paddedSeconds: string = String(seconds).padStart(2, '0');
  if (hours > 0) {
    const paddedMinutes: string = String(minutes).padStart(2, '0');
    return String(hours) + ':' + paddedMinutes + ':' + paddedSeconds;
  }
  return String(minutes) + ':' + paddedSeconds;
}

/** Formats the elapsed/total label shown inside the corner mini-player. */
export function formatMiniPlayerTime(positionMs: number, durationMs: number): string {
  const pos: string = formatClockSegment(positionMs);
  if (durationMs <= 0) {
    return pos;
  }
  return pos + ' / ' + formatClockSegment(durationMs);
}
