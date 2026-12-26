/**
 * Holds the single live playback session across `NavPathStack` navigation when
 * the player is minimised to the corner overlay (`MiniPlayerOverlay.ets`).
 *
 * State transitions delegate to the pure rules in `core/MiniPlayer.ts`.
 * Reactive snapshots are published to `AppStorage` under the exported keys
 * below so `pages/Index.ets` and `player/MiniPlayerOverlay.ets` re-render
 * without coupling pages to playback internals.
 */

import { media } from '@kit.MediaKit';
import { image } from '@kit.ImageKit';

import { AvPlayerController } from './AvPlayerController';
import type { AvPlayerControllerCallbacks } from './AvPlayerController';
import { PlaybackSessionReporter } from './PlaybackSessionReporter';
import type { PlaybackTeardownOutcome } from './PlaybackSessionReporter';

import {
  emptyMiniPlayerSnapshot,
  enterMiniPlayerFullscreen,
  handleMiniPlayerPlaybackEnded,
  handleMiniPlayerPlaybackError,
  minimiseMiniPlayer,
  restoreMiniPlayer,
  shouldShowMiniPlayer,
  stopMiniPlayer,
  updateMiniPlayerPhase,
  updateMiniPlayerProgress,
  updateMiniPlayerTitle,
} from '../core/MiniPlayer';
import type { MiniPlayerSnapshot } from '../core/MiniPlayer';
import type { PlayerPhase } from '../core/PlayerStage';
import type { QueueItem } from '../core/EndOfPlayback';
import type { PlaybackInfoResponse } from '../core/Types/Playback';
import type { Work } from '../core/Types/Work';

import { fetchWorkArtworkByPriority, COVER_ARTWORK_PRIORITY } from '../data/ArtworkRepository';
import { getNavStack, pushRoute } from '../navigation/NavStack';
import { ROUTES } from '../navigation/Routes';
import type { PlayerRouteParams } from '../navigation/Routes';
import { logError, logInfo } from '../util/Log';

const LOG_TAG: string = 'PlayerSessionStore';

const MINI_TICK_INTERVAL_MS: number = 500;
const MINI_HEARTBEAT_INTERVAL_MS: number = 10000;
/** How long sign-out or a profile change may wait for the last progress save. */
const SESSION_CHANGE_WAIT_MS: number = 3000;

export const MINI_PLAYER_VISIBLE_KEY: string = 'miniPlayerVisible';
export const MINI_PLAYER_TITLE_KEY: string = 'miniPlayerTitle';
export const MINI_PLAYER_POSITION_MS_KEY: string = 'miniPlayerPositionMs';
export const MINI_PLAYER_DURATION_MS_KEY: string = 'miniPlayerDurationMs';
export const MINI_PLAYER_IS_PLAYING_KEY: string = 'miniPlayerIsPlaying';
export const MINI_PLAYER_ARTWORK_KEY: string = 'miniPlayerArtwork';

/** Complete live session transferred between `pages/Player.ets` and this store. */
export interface LivePlayerSession {
  controller: AvPlayerController;
  reporter: PlaybackSessionReporter | null;
  currentInfo: PlaybackInfoResponse | null;
  currentWork: Work | null;
  mediaFileId: string;
  workId: string;
  title: string;
  localPath: string;
  positionMs: number;
  durationMs: number;
  bufferedPositionMs: number;
  isPlaying: boolean;
  phase: PlayerPhase;
  hasStartedOnce: boolean;
  currentSourceOffsetMs: number;
  absoluteDurationMs: number;
  muted: boolean;
  selectedSubtitleId: string;
  selectedAudioId: string;
  userSubtitleChoice: string | null;
  userAudioStreamIndex: number | null;
  hasTracks: boolean;
  qualityLabel: string;
  upNext: QueueItem[];
  history: QueueItem[];
}

class PlayerSessionStoreImpl {
  private snapshot: MiniPlayerSnapshot = emptyMiniPlayerSnapshot();
  private activeSession: LivePlayerSession | null = null;
  private artwork: image.PixelMap | undefined = undefined;
  private artworkWorkId: string = '';
  private tickHandle: number | null = null;
  private heartbeatHandle: number | null = null;
  /** Sessions whose teardown is running: a guard per session, so closing one never skips another. */
  private tearingDown: LivePlayerSession[] = [];

  public getActiveController(): AvPlayerController | null {
    return this.activeSession !== null ? this.activeSession.controller : null;
  }

  public getSnapshot(): MiniPlayerSnapshot {
    return this.snapshot;
  }

  /** Marks a fullscreen playback session active. Any minimised session is stopped first, also one of the same file: the page
   * that calls this owns a new player, and a restore has already claimed its session through `takeSessionForRestore`. */
  public beginFullscreen(mediaFileId: string, workId: string, title: string, localPath: string): void {
    const existing = this.activeSession;
    if (existing !== null) {
      void this.teardownLiveSession(existing, { kind: 'stop', reason: 'user_stopped' });
      this.activeSession = null;
      this.clearTimers();
    }
    this.snapshot = enterMiniPlayerFullscreen(this.snapshot, {
      mediaFileId: mediaFileId,
      workId: workId,
      title: title,
      localPath: localPath,
    });
    this.publish();
  }

  /** Hands a running `Player.ets` session into the corner mini-player without stopping playback. */
  public enterMinimised(session: LivePlayerSession): void {
    session.controller.setSurfaceTeardownSuppressed(true);
    session.controller.setCallbacks(this.buildMinimisedCallbacks(session));
    this.activeSession = session;

    let next: MiniPlayerSnapshot = enterMiniPlayerFullscreen(this.snapshot, {
      mediaFileId: session.mediaFileId,
      workId: session.workId,
      title: session.title,
      localPath: session.localPath,
    });
    next = updateMiniPlayerPhase(next, session.phase);
    next = updateMiniPlayerProgress(next, session.positionMs, session.durationMs, session.isPlaying);
    next = minimiseMiniPlayer(next);
    this.snapshot = next;
    this.publish();

    if (shouldShowMiniPlayer(this.snapshot)) {
      this.startTimers();
      void this.ensureArtwork(session.workId);
      logInfo(LOG_TAG, 'minimised playback session kept alive');
    }
  }

  /** Claims the live minimised session back for `pages/Player.ets`, returning `null` if none exists. */
  public takeSessionForRestore(mediaFileId: string): LivePlayerSession | null {
    const session = this.activeSession;
    if (session === null || session.mediaFileId !== mediaFileId) {
      return null;
    }
    this.clearTimers();
    this.activeSession = null;
    this.snapshot = restoreMiniPlayer(this.snapshot);
    this.publish();
    return session;
  }

  /** Restores the minimised player to fullscreen by pushing `ROUTES.Player`. */
  public restoreToFullscreen(): void {
    const session = this.activeSession;
    if (session === null || this.snapshot.mode !== 'minimised') {
      return;
    }
    const positionMs: number = session.controller.getCurrentPositionMs();
    session.positionMs = positionMs;
    session.controller.setSurfaceTeardownSuppressed(true);
    this.clearTimers();
    this.snapshot = restoreMiniPlayer(this.snapshot);
    this.publish();

    const params: PlayerRouteParams = {
      mediaFileId: session.mediaFileId,
      workId: session.workId,
      startPositionMs: positionMs,
      localPath: session.localPath.length > 0 ? session.localPath : undefined,
      queue: session.upNext.slice(),
      resumeFromMiniPlayer: true,
    };
    pushRoute(getNavStack(), ROUTES.Player, params);
  }

  /** Stops the minimised playback session cleanly and hides the corner overlay. */
  public async stopFromMiniPlayer(): Promise<void> {
    const session = this.activeSession;
    this.clearTimers();
    this.activeSession = null;
    this.snapshot = stopMiniPlayer();
    this.artwork = undefined;
    this.artworkWorkId = '';
    this.publish();

    if (session !== null) {
      await this.teardownLiveSession(session, { kind: 'stop', reason: 'user_stopped' });
    }
  }

  /**
   * Stops the minimised player before the tokens change hands. An unreachable server must not hold the old session on the
   * device, so the wait is bounded. Whatever is still unsent afterwards is dropped: the reporters read the token when they
   * send, so a late save would be recorded for the next profile.
   */
  public async stopForSessionChange(): Promise<void> {
    let timer: number = -1;
    const deadline: Promise<void> = new Promise<void>((resolve: () => void): void => {
      timer = setTimeout(resolve, SESSION_CHANGE_WAIT_MS);
    });
    try {
      await Promise.race([this.stopFromMiniPlayer(), deadline]);
    } finally {
      clearTimeout(timer);
      this.tearingDown.forEach((session: LivePlayerSession): void => {
        if (session.reporter !== null) {
          session.reporter.abandon();
        }
      });
    }
  }

  /** Clears stale minimised state when a fullscreen player exits normally. */
  public clearIfMatching(mediaFileId: string): void {
    if (this.snapshot.mediaFileId === mediaFileId && this.activeSession === null) {
      this.snapshot = stopMiniPlayer();
      this.artwork = undefined;
      this.artworkWorkId = '';
      this.publish();
    }
  }

  private buildMinimisedCallbacks(session: LivePlayerSession): AvPlayerControllerCallbacks {
    const callbacks: AvPlayerControllerCallbacks = {
      onStateChange: (state: media.AVPlayerState, reason: media.StateChangeReason): void => {
        if (this.activeSession !== session) {
          return;
        }
        session.isPlaying = state === 'playing';
        this.snapshot = updateMiniPlayerProgress(
          this.snapshot,
          session.controller.getCurrentPositionMs(),
          session.durationMs,
          session.isPlaying
        );
        if (state === 'playing') {
          this.reportEnteredPlaying(session);
          this.startHeartbeat(session);
        } else if (state === 'paused') {
          this.clearHeartbeat();
          if (session.reporter !== null) {
            const pos: number = session.controller.getCurrentPositionMs();
            session.reporter.reportHeartbeat(pos);
            session.reporter.reportPause(pos);
          }
        } else if (state === 'stopped' || state === 'released') {
          this.clearHeartbeat();
        }
        this.publish();
      },
      onDurationResolved: (durationMs: number): void => {
        if (this.activeSession !== session) {
          return;
        }
        session.durationMs = durationMs;
        if (session.reporter !== null) {
          session.reporter.updateDurationMs(durationMs);
        }
        this.snapshot = updateMiniPlayerProgress(
          this.snapshot,
          session.controller.getCurrentPositionMs(),
          durationMs,
          session.isPlaying
        );
        this.publish();
      },
      onEndOfStream: (): void => {
        if (this.activeSession !== session) {
          return;
        }
        void this.handleMinimisedEnded(session);
      },
      onError: (message: string): void => {
        if (this.activeSession !== session) {
          return;
        }
        logError(LOG_TAG, 'minimised playback error: ' + message);
        void this.handleMinimisedError(session, message);
      },
    };
    return callbacks;
  }

  /** The same rule as `Player.ets#handleEnteredPlaying`: one `start` per negotiated session, `resume` after that. */
  private reportEnteredPlaying(session: LivePlayerSession): void {
    if (session.reporter === null) {
      return;
    }
    if (!session.hasStartedOnce) {
      session.hasStartedOnce = true;
      session.reporter.reportStart();
      return;
    }
    session.reporter.reportResume(session.controller.getCurrentPositionMs());
  }

  private async handleMinimisedEnded(session: LivePlayerSession): Promise<void> {
    this.clearTimers();
    this.activeSession = null;
    this.snapshot = handleMiniPlayerPlaybackEnded(this.snapshot);
    this.artwork = undefined;
    this.artworkWorkId = '';
    this.publish();
    await this.teardownLiveSession(session, { kind: 'stop', reason: 'completed' });
  }

  private async handleMinimisedError(session: LivePlayerSession, message: string): Promise<void> {
    this.clearTimers();
    this.activeSession = null;
    this.snapshot = handleMiniPlayerPlaybackError(this.snapshot);
    this.artwork = undefined;
    this.artworkWorkId = '';
    this.publish();
    await this.teardownLiveSession(session, { kind: 'error', message: message });
  }

  private async teardownLiveSession(session: LivePlayerSession, outcome: PlaybackTeardownOutcome): Promise<void> {
    if (this.tearingDown.indexOf(session) !== -1) {
      return;
    }
    this.tearingDown.push(session);
    try {
      session.controller.setSurfaceTeardownSuppressed(false);
      // Read before the controller clears it, then stop the player at once: the reporter waits for the network.
      const positionMs: number = session.controller.getCurrentPositionMs();
      await session.controller.teardown();
      if (session.reporter !== null) {
        await session.reporter.teardown(outcome, positionMs);
      }
    } finally {
      this.tearingDown = this.tearingDown.filter((entry: LivePlayerSession): boolean => entry !== session);
    }
  }

  private async ensureArtwork(workId: string): Promise<void> {
    if (workId.length === 0 || this.artworkWorkId === workId) {
      return;
    }
    this.artworkWorkId = workId;
    const result = await fetchWorkArtworkByPriority(workId, COVER_ARTWORK_PRIORITY);
    if (result.kind === 'ok' && this.activeSession !== null && this.activeSession.workId === workId) {
      this.artwork = result.value;
      this.publish();
    }
  }

  private startTimers(): void {
    this.clearTimers();
    this.tickHandle = setInterval((): void => {
      const session = this.activeSession;
      if (session === null) {
        this.clearTimers();
        return;
      }
      const pos: number = session.controller.getCurrentPositionMs();
      session.positionMs = pos;
      this.snapshot = updateMiniPlayerProgress(this.snapshot, pos, session.durationMs, session.isPlaying);
      if (session.title.length > 0 && this.snapshot.title !== session.title) {
        this.snapshot = updateMiniPlayerTitle(this.snapshot, session.title);
      }
      this.publish();
    }, MINI_TICK_INTERVAL_MS);

    if (this.activeSession !== null && this.activeSession.isPlaying) {
      this.startHeartbeat(this.activeSession);
    }
  }

  private startHeartbeat(session: LivePlayerSession): void {
    this.clearHeartbeat();
    this.heartbeatHandle = setInterval((): void => {
      if (this.activeSession !== session || session.reporter === null) {
        this.clearHeartbeat();
        return;
      }
      session.reporter.reportHeartbeat(session.controller.getCurrentPositionMs());
    }, MINI_HEARTBEAT_INTERVAL_MS);
  }

  private clearHeartbeat(): void {
    if (this.heartbeatHandle !== null) {
      clearInterval(this.heartbeatHandle);
      this.heartbeatHandle = null;
    }
  }

  private clearTimers(): void {
    if (this.tickHandle !== null) {
      clearInterval(this.tickHandle);
      this.tickHandle = null;
    }
    this.clearHeartbeat();
  }

  private publish(): void {
    AppStorage.setOrCreate<boolean>(MINI_PLAYER_VISIBLE_KEY, shouldShowMiniPlayer(this.snapshot));
    AppStorage.setOrCreate<string>(MINI_PLAYER_TITLE_KEY, this.snapshot.title);
    AppStorage.setOrCreate<number>(MINI_PLAYER_POSITION_MS_KEY, this.snapshot.positionMs);
    AppStorage.setOrCreate<number>(MINI_PLAYER_DURATION_MS_KEY, this.snapshot.durationMs);
    AppStorage.setOrCreate<boolean>(MINI_PLAYER_IS_PLAYING_KEY, this.snapshot.isPlaying);
    AppStorage.setOrCreate<image.PixelMap | undefined>(MINI_PLAYER_ARTWORK_KEY, this.artwork);
  }
}

export const playerSessionStore: PlayerSessionStoreImpl = new PlayerSessionStoreImpl();
