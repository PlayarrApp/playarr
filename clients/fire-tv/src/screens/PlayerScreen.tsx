/**
 * The real Player screen (design doc §7: "`/player/:id` -> `Player.tsx`
 * (584) -> `PlayerScreen.tsx`"), built on `VegaPlaybackEngine`/
 * `VegaVideoSurface` from `platform/media/`.
 *
 * ============================ MOUNTING CONTRACT ============================
 * Design doc §4.2/§4.3: `PlayerScreen` is SHELL-MOUNTED, not routed -- there
 * is no `ROUTES.player` and this file must never be registered against one.
 * A later stage mounts exactly one `<PlayerScreen ref={...} />` inside
 * `App.tsx`'s render tree (sibling to, not inside, `<AppShellNavigator>`'s
 * content stack), so it survives every navigation the same way tv-web's own
 * `<Player>` does at its `App.tsx:~470-540`. That later stage drives this
 * component entirely through the imperative handle below -- it never passes
 * a `mediaFileId` prop, because there is no `mediaFileId` to pass until
 * something (`WorkDetailScreen`'s `onPlay`, `MusicDetailScreen`'s inline
 * player, a resumed session) actually calls `show()`:
 *
 *   const playerRef = useRef<PlayerScreenHandle>(null);
 *   ...
 *   <PlayerScreen ref={playerRef} userId={currentProfile?.id} onClose={...} />
 *   ...
 *   <WorkDetailScreen onPlay={(mediaFileId) => playerRef.current?.show(mediaFileId)} />
 *
 * `show()`/`hide()`/`stop()`/`isVisible()` are the whole contract:
 *
 *  - `show(mediaFileId, options?)` negotiates playback and starts it. Safe
 *    to call again with a different `mediaFileId` while something is
 *    already playing -- the previous session is closed out cleanly first
 *    (`VegaPlaybackEngine.load()`'s own single-decoder teardown handles the
 *    native side; this file closes the previous analytics session before
 *    that).
 *  - `hide()` stops RENDERING the visual surface only -- playback continues
 *    underneath. This is deliberate, not a bug: design doc §4.2's whole
 *    reason `PlayerScreen` is shell-mounted rather than routed is "so a
 *    minimised music player survives navigation". A shell wiring a music
 *    detail screen's inline mini-player calls `hide()`, not `stop()`.
 *  - `stop()` pauses playback, closes the current analytics session,
 *    flushes final watch progress, and hides the surface -- the real "stop
 *    and go back" action. This screen's own Back-button handling calls
 *    `stop()` (after the controls overlay has been dismissed): exiting
 *    playback must stop audio and video and flush progress, awaited.
 *  - `isVisible()` lets the shell avoid remounting or re-showing a player
 *    that is already visible for the same title.
 * =============================================================================
 *
 * Deliberately narrowed scope, stated explicitly (this repo's own
 * established pattern -- see `WorkDetailScreen.tsx`/`ApiClientProvider.tsx`
 * for the same posture): quality-tier selection
 * (`settings/PlayerSettingsScreen.tsx`'s own "later, not-yet-built step"
 * comment), mid-session audio-track switching (tv-web's own
 * `usePlaybackEngine.ts` re-negotiates an entirely new on-demand HLS
 * session for this, real complexity this pass does not attempt), and a
 * playlist/next-episode queue are all left for a later pass. What genuinely
 * works end to end: negotiation, HLS playback via `VegaPlaybackEngine`,
 * sidecar subtitle tracks, play/pause/seek transport control (remote keys
 * and an on-screen bar), watch-progress persistence, and playback-session
 * analytics events.
 */
import React, {forwardRef, useCallback, useEffect, useImperativeHandle, useMemo, useRef, useState} from 'react';
import {ActivityIndicator, Pressable, StyleSheet, Text, View} from 'react-native';
import type {PlaybackQualityOption} from '@playarr-tv/api-client';
import type {PlaybackEventKind} from '@playarr-tv/api-client';
import type {PlaybackInfo} from '@playarr-tv/api-client';
import {useAsyncData, type AsyncState} from '@playarr-tv/api-client/react';
import {TokenStore} from '@playarr-tv/device-auth';
import type {PlaybackEngineState} from '@playarr-tv/player-core';
import {useApiClient} from '../api/ApiClientProvider';
import {ensureFireTvAccessToken} from '../auth/session';
import {useLanguage, type ResolvedLanguage} from '../i18n/LanguageProvider';
import {useAppForeground, useRemoteKey} from '../platform';
import {TvFocusScope, focusNode} from '../platform/focus';
import {reportQuery} from '../debug/parityControl';
import {audioCodecName, audioTrackLabel} from '../lib/trackLabels';
import {useBackLayer} from '../navigation/backPolicy';
import {DarkSurface} from '../theme/ThemeProvider';
import {PlayerChrome, type ChromeControl} from '../player/PlayerChrome';
import {QualityMenu, originalLabel} from '../player/QualityMenu';
import {Sheet, SheetOption} from '../tv/Sheet';
import {getSharedVegaPlaybackEngine} from '../platform/media/VegaPlaybackEngine';
import {VegaVideoSurface} from '../platform/media/VegaVideoSurface';
import {negotiationErrorText, playbackCapabilities} from '../lib/playbackCapabilities';
import {readPlayerDefaults} from '../lib/playerDefaults';
import {clearActivePlayerSession, readActivePlayerSession, writeActivePlayerSession} from '../lib/playerSession';
import {colour} from '../theme/tokens';
import {progressWriterFor} from '../lib/progressWriter';
import {resumeSecondsFromServer, settleWithin, shouldWriteProgress} from '../lib/progressRules';
import {resolveBack, showSpinner} from './playerStage';
import {sh, sw} from '../theme/scale';

export interface PlayerLaunchOptions {
  /** Absolute source timestamp to resume at, in seconds. `undefined` falls back to a persisted `lib/playerSession.ts` resume position for this `mediaFileId` (if any), then to the beginning. */
  startPositionSeconds?: number;
  /** Shown in the transport bar while real work metadata is unavailable (there is none here -- the caller usually already has the title from whatever screen launched playback). */
  title?: string;
  /** The saved quality for the file: its id and the transcoding profile (`null` or missing plays the original). */
  qualityId?: string;
  profile?: string | null;
  /** The titles that play one after another (an episode list, a playlist), in order; the launched file is one of them. Empty or missing is a single title. */
  queue?: {mediaFileId: string; title: string}[];
}

export interface PlayerScreenHandle {
  show(mediaFileId: string, options?: PlayerLaunchOptions): void;
  hide(): void;
  /** Resolves once the final progress write and session close have settled (bounded). */
  stop(): Promise<void>;
  isVisible(): boolean;
}

export interface PlayerScreenProps {
  /** The signed-in profile's id, purely to scope `lib/playerSession.ts`'s persisted resume bookkeeping per profile. `undefined` before a profile is selected. */
  userId?: string;
  /** Called when the user backs out of a visible player. NOT called for a programmatic `hide()`/`stop()` -- see this file's own top comment for the Back-vs-Stop distinction. */
  onClose?: () => void;
  /** Called whenever the player's surface appears or goes away (the shell hides the page under it while it is up). */
  onVisibleChange?: (visible: boolean) => void;
}

function formatClock(totalSeconds: number): string {
  if (!Number.isFinite(totalSeconds) || totalSeconds < 0) return '0:00';
  const seconds = Math.floor(totalSeconds % 60);
  const minutes = Math.floor(totalSeconds / 60) % 60;
  const hours = Math.floor(totalSeconds / 3600);
  const pad = (value: number) => String(value).padStart(2, '0');
  return hours > 0 ? `${hours}:${pad(minutes)}:${pad(seconds)}` : `${minutes}:${pad(seconds)}`;
}

interface ActiveSession {
  sessionId: string;
  mediaFileId: string;
  startedEvent: boolean;
  /** The server was told this session is over. Playback can still go on: a replay after the end, or a stream that recovers from an error. */
  closed: boolean;
  /** The viewer left it (Back, another title, another quality). Nothing more is saved for it, and it must not start. */
  left: boolean;
  /** Its position was saved when it ended or failed, and it has not played since. */
  settled: boolean;
  /** It finished loading while the app was in the background: it starts when the viewer comes back. */
  startOnReturn: boolean;
  /**
   * How far the engine is with THIS session. The engine is shared and keeps reporting the previous title until the new
   * load begins, so its position belongs to this session only once `loaded`, and may be saved only once `started`.
   */
  engine: 'waiting' | 'requested' | 'loaded' | 'started';
}

/** Whether the engine's position is this session's own (see `ActiveSession.engine`). */
const hasEngine = (session: ActiveSession): boolean => session.engine === 'loaded' || session.engine === 'started';

const FIRE_TV_PLAYER_COPY: Record<ResolvedLanguage, {decodeError: string; castUnavailable: string}> = {
  en: {
    decodeError: 'This device cannot decode it (often its audio format). Choose a quality below to have the server convert it.',
    castUnavailable: 'Casting is not available on this TV',
  },
  th: {
    decodeError: 'อุปกรณ์นี้ไม่สามารถถอดรหัสไฟล์นี้ได้ (มักเกิดจากรูปแบบเสียง) เลือกคุณภาพด้านล่างเพื่อให้เซิร์ฟเวอร์แปลงไฟล์ให้',
    castUnavailable: 'ทีวีเครื่องนี้ไม่รองรับการแคสต์',
  },
  ja: {
    decodeError: 'この端末ではデコードできません（音声形式が原因の場合があります）。下の画質を選んでサーバー側で変換してください。',
    castUnavailable: 'このテレビではキャストを利用できません',
  },
};

export const PlayerScreen = forwardRef<PlayerScreenHandle, PlayerScreenProps>(function PlayerScreen(
  {userId, onClose, onVisibleChange},
  ref
): JSX.Element | null {
  const client = useApiClient();
  const {t, language} = useLanguage();
  // One VegaPlaybackEngine for the app's whole lifetime (design doc §6.3's
  // single-decoder discipline) -- see getSharedVegaPlaybackEngine's own
  // comment. `new TokenStore()` here matches the established precedent
  // `ApiClientProvider.tsx`'s own doc comment states explicitly: multiple
  // independent TokenStore() instances all read/write the same underlying
  // storage, so there is nothing to share by threading one through props.
  const engine = useMemo(() => getSharedVegaPlaybackEngine(), []);
  const tokenStore = useMemo(() => new TokenStore(), []);
  const progress = useMemo(() => progressWriterFor(client), [client]);
  // Positions an earlier run of the app, or this profile before it signed out, could not deliver.
  useEffect(() => progress.flush(), [progress, userId]);
  const foreground = useAppForeground();
  const foregroundRef = useRef(foreground);
  foregroundRef.current = foreground;

  const [mediaFileId, setMediaFileId] = useState<string | null>(null);
  const [launchOptions, setLaunchOptions] = useState<PlayerLaunchOptions>({});
  const [visible, setVisible] = useState(false);
  const [controlsVisible, setControlsVisible] = useState(true);
  const [focusedControl, setFocusedControl] = useState<ChromeControl | null>('play');
  // What the native focus really is (set by the controls' own onFocus), for the retries that put it on Play.
  const nativeControl = useRef<ChromeControl | null>(null);
  const [menu, setMenu] = useState<'quality' | 'subtitles' | 'audio' | 'playlist' | 'info' | 'cast' | null>(null);
  const [seekTarget, setSeekTarget] = useState<number | null>(null);
  const [quality, setQuality] = useState<{id: string; profile?: string}>({id: 'original'});
  const [engineState, setEngineState] = useState<PlaybackEngineState>(() => engine.getState());

  const visibleRef = useRef(visible);
  visibleRef.current = visible;
  useEffect(() => {
    onVisibleChange?.(visible);
  }, [visible, onVisibleChange]);

  // Read once per player: the switches change in Settings, not while a title plays.
  const [forceDefaults] = useState(readPlayerDefaults);
  const capabilities = quality.profile ? playbackCapabilities(forceDefaults, {profile: quality.profile, forceTranscode: true}) : playbackCapabilities(forceDefaults);
  // The answer names its title: React can draw the answer for one title together with the choice of the next one.
  const negotiated = useAsyncData(
    async () => ({mediaFileId, info: await client.getPlaybackInfo(mediaFileId as string, capabilities)}),
    [client, mediaFileId, JSON.stringify(capabilities)],
    {enabled: Boolean(mediaFileId)},
  );
  const negotiation = useMemo((): AsyncState<PlaybackInfo> => {
    if (negotiated.status !== 'ready') return negotiated;
    return negotiated.data.mediaFileId === mediaFileId ? {status: 'ready', data: negotiated.data.info} : {status: 'loading'};
  }, [negotiated, mediaFileId]);
  // The title the viewer wants now. An effect of an earlier render can still run after Back or another choice.
  const wantedRef = useRef<string | null>(null);

  const loadedSessionIdRef = useRef<string | null>(null);
  const sessionRef = useRef<ActiveSession | null>(null);
  // Read from the engine, not from the last render: an exit handler runs before React has drawn the newest position.
  const readPlayback = useCallback(() => {
    const {currentTimeSeconds, durationSeconds} = engine.getState();
    return {
      positionMs: Math.max(0, Math.round(currentTimeSeconds * 1000)),
      durationMs: Math.max(0, Math.round(durationSeconds * 1000)),
    };
  }, [engine]);

  // Mirrors `ApiClientProvider.tsx`'s `getAccessToken` seam, but through
  // `ensureFireTvAccessToken` rather than a raw stored token: playback can
  // run for hours, comfortably longer than a short-lived access token's
  // lifetime, and `player-shaka`'s `setAuthHeaderProvider` contract (which
  // `VegaPlaybackEngine` mirrors by name) is called on every single Shaka
  // request specifically so a mid-session refresh is transparent to
  // in-flight playback. A rejected refresh resolves to `undefined` here
  // rather than throwing -- `attachAuth` (`platform/media/authTransport.ts`)
  // already treats a missing token as "send the request unauthenticated",
  // a real, visible 401 rather than an unhandled rejection inside Shaka's
  // own request pipeline.
  useEffect(() => {
    engine.setAuthHeaderProvider(() =>
      ensureFireTvAccessToken(client, tokenStore).catch(() => undefined)
    );
  }, [client, engine, tokenStore]);

  useEffect(
    () =>
      engine.onStateChange((state) => {
        // Only a load of its own reports "loading", and only a load that reached "playing" has a position worth saving:
        // a stalled or failed start must never overwrite the server's resume point.
        const session = sessionRef.current;
        if (session?.engine === 'requested' && state.state === 'loading') session.engine = 'loaded';
        else if (session && hasEngine(session) && state.state === 'playing') {
          session.engine = 'started';
          session.settled = false;
        }
        setEngineState(state);
      }),
    [engine]
  );

  const flushProgress = useCallback(
    (session: ActiveSession, options: {completed?: boolean; final?: boolean} = {}): Promise<void> => {
      const completed = options.completed ?? false;
      const {positionMs, durationMs} = readPlayback();
      if (session.left || session.settled) return Promise.resolve();
      if (!shouldWriteProgress({positionMs, completed, playbackStarted: session.engine === 'started'})) {
        return Promise.resolve();
      }
      return progress.save(session.mediaFileId, {positionMs, durationMs, completed}, {final: options.final});
    },
    [progress, readPlayback]
  );

  /** Tells the server the session is over, once. Best-effort: a dead network must not wedge the exit. */
  const closeSession = useCallback(
    (session: ActiveSession, event: PlaybackEventKind): Promise<void> => {
      if (session.closed) return Promise.resolve();
      session.closed = true;
      return client.recordPlaybackEvent(session.sessionId, event).then(
        () => undefined,
        () => undefined
      );
    },
    [client]
  );

  /** The viewer leaves the current session: its final position is saved to its own title. */
  const leaveSession = useCallback((): Promise<void> => {
    const session = sessionRef.current;
    if (!session || session.left) return Promise.resolve();
    // Back can come before React has drawn the end.
    const completed = session.engine === 'started' && engine.getState().state === 'ended';
    const saved = flushProgress(session, {completed, final: true});
    session.left = true;
    const closed = closeSession(session, {kind: 'stop', position_ms: readPlayback().positionMs, reason: completed ? 'completed' : 'user_stopped'});
    return Promise.all([saved, closed]).then(() => undefined);
  }, [closeSession, engine, flushProgress, readPlayback]);

  // Seeking: each press moves a pending target; the seek itself commits once the viewer settles (rapid presses, one request).
  const seekTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const pendingSeek = useRef<number | null>(null);
  const seekStreak = useRef({count: 0, at: 0});
  const commitSeek = useCallback(() => {
    if (seekTimer.current) clearTimeout(seekTimer.current);
    seekTimer.current = null;
    const target = pendingSeek.current;
    pendingSeek.current = null;
    setSeekTarget(null);
    if (target !== null) void engine.seek(target);
  }, [engine]);

  /** Ends whatever is playing: playback stops at once, and its final position goes to its own title. */
  const endPlayback = useCallback((): Promise<void> => {
    // A seek the viewer already asked for counts, even when they leave before it commits.
    commitSeek();
    const paused = engine.pause().catch(() => undefined);
    return Promise.all([paused, leaveSession()]).then(() => undefined);
  }, [commitSeek, engine, leaveSession]);

  /** Starts playback, unless the viewer goes while the native player is still starting: then it must not win. */
  const startPlayback = useCallback(async (): Promise<void> => {
    const session = sessionRef.current;
    await engine.play();
    const current = sessionRef.current;
    // Once the next session has asked for its own load, the engine is no longer this one's to pause.
    const left = session?.left === true && (current === session || current?.engine === 'waiting');
    if (!foregroundRef.current || left) await engine.pause();
  }, [engine]);

  const recordEvent = useCallback(
    (event: PlaybackEventKind) => {
      const session = sessionRef.current;
      if (!session || session.closed) return;
      void client.recordPlaybackEvent(session.sessionId, event).catch(() => undefined);
    },
    [client]
  );

  // Negotiates and loads whenever `show()` sets a fresh `mediaFileId` and
  // negotiation resolves -- guarded by `loadedSessionIdRef` so an unrelated
  // re-render (e.g. `engineState` ticking on every `timeupdate`) never
  // re-triggers this. A brand-new `session_id` always means a genuinely new
  // negotiation happened (a fresh `show()` call, or a retried negotiation
  // after a transient failure), which is exactly when a reload is correct.
  useEffect(() => {
    if (negotiation.status !== 'ready' || !mediaFileId || wantedRef.current !== mediaFileId) return;
    const info = negotiation.data;
    if (loadedSessionIdRef.current === info.session_id) return;
    loadedSessionIdRef.current = info.session_id;

    // A new quality of the same title (`show()` already ended another title). The old stream played on, and took seeks,
    // while this one was negotiated: the new one starts where the old one is now, and that position is saved.
    const replaced = sessionRef.current;
    let livePosition: number | undefined;
    if (replaced && !replaced.left && replaced.mediaFileId === mediaFileId && hasEngine(replaced)) {
      commitSeek();
      livePosition = readPlayback().positionMs / 1000;
    }
    void leaveSession();

    engine.setPlaybackSessionId(info.session_id);
    engine.setDurationHint(info.duration_ms / 1000);
    const session: ActiveSession = {sessionId: info.session_id, mediaFileId, startedEvent: false, closed: false, left: false, settled: false, startOnReturn: false, engine: 'waiting'};
    sessionRef.current = session;
    // Back or another title can end this session while a step below is still in flight; the next step must then not run,
    // or the title would start playing behind the page.
    const isCurrent = () => sessionRef.current === session && !session.left;

    const persisted = readActivePlayerSession(userId);
    const localSeconds = persisted?.mediaFileId === mediaFileId ? persisted.startPositionSeconds : undefined;

    // Resume point: where the replaced stream is, else an explicit launch position, else the newer of the server's row
    // (the same call the web client makes) and a position this device has not delivered yet, else the local session if
    // the server could not be reached.
    const unsaved = progress.pending(mediaFileId);
    const unsavedSeconds = unsaved && !unsaved.completed ? unsaved.positionMs / 1000 : undefined;
    const askedPosition = livePosition ?? launchOptions.startPositionSeconds;
    const resolveStart: Promise<number | undefined> =
      askedPosition !== undefined
        ? Promise.resolve(askedPosition)
        : client.getWatchProgress(mediaFileId).then(
            (row) => (unsaved && !(Date.parse(row.updated_at ?? '') > unsaved.occurredAtMs) ? unsavedSeconds : resumeSecondsFromServer(row)),
            () => (unsaved ? unsavedSeconds : localSeconds)
          );

    void resolveStart
      .then(async (startPositionSeconds) => {
        if (!isCurrent()) return;
        writeActivePlayerSession(userId, {mediaFileId, startPositionSeconds, title: launchOptions.title});
        session.engine = 'requested';
        await engine.load({url: client.resolveUrl(info.url), mimeType: info.mime_type, startPositionSeconds});
        if (!isCurrent()) return;
        // Start first: a sidecar subtitle that never resolves or fails must not leave a loaded title paused.
        // Never behind the home screen of the TV, though: the viewer would lose their place in what they did not see.
        if (!foregroundRef.current) session.startOnReturn = true;
        else await startPlayback();
        if (info.subtitle_tracks.length === 0 || !isCurrent()) return;
        try {
          await engine.addExternalSubtitleTracks(
            info.subtitle_tracks.map((track) => ({
              id: track.id,
              url: client.resolveUrl(track.url),
              label: track.label,
              language: track.language ?? undefined,
              forced: track.forced,
            }))
          );
          await engine.selectSubtitleTrack(info.selected_subtitle_track_id ?? null);
        } catch {
          // Subtitles are optional; playback carries on without them.
        }
      })
      .catch(() => {
        // A rejected load()/play() already lands in engine.getState().error
        // via VegaPlaybackEngine's own reportFatalError -- this catch
        // exists only so it does not ALSO surface as an unhandled
        // rejection here.
      });
  }, [negotiation, mediaFileId, client, engine, launchOptions, userId, leaveSession, commitSeek, progress, readPlayback, startPlayback]);

  // Drives session-lifecycle events off real engine state transitions,
  // rather than off the actions (play()/pause()/seek()) that caused them --
  // this also correctly reports state changes the engine makes on its own
  // (e.g. buffering resolving back to "playing" needs no event; ending
  // naturally does).
  const previousEngineStateRef = useRef(engineState.state);
  useEffect(() => {
    const previous = previousEngineStateRef.current;
    previousEngineStateRef.current = engineState.state;
    const session = sessionRef.current;
    // Until this session's own load began, the state is the previous stream's: its end or error is not this one's.
    if (!session || session.mediaFileId !== mediaFileId || session.left || !hasEngine(session)) return;

    if (engineState.state === 'ready' && !session.startedEvent) {
      session.startedEvent = true;
      recordEvent({kind: 'start'});
    } else if (engineState.state === 'playing' && previous === 'paused') {
      recordEvent({kind: 'resume', position_ms: readPlayback().positionMs});
    } else if (engineState.state === 'paused' && previous === 'playing') {
      recordEvent({kind: 'pause', position_ms: readPlayback().positionMs});
      void flushProgress(session);
    } else if (engineState.state === 'ended') {
      void flushProgress(session, {completed: true, final: true});
      session.settled = true;
      void closeSession(session, {kind: 'stop', position_ms: readPlayback().positionMs, reason: 'completed'});
      clearActivePlayerSession();
    } else if (engineState.state === 'error' && engineState.error) {
      void flushProgress(session, {final: true});
      session.settled = true;
      void closeSession(session, {kind: 'error', message: engineState.error.message});
    }
  }, [engineState.state, engineState.error, mediaFileId, recordEvent, flushProgress, closeSession, readPlayback]);

  // A lightweight heartbeat while genuinely playing -- ten seconds matches
  // tv-web's own `usePlaybackEngine.ts` cadence, frequent enough for a
  // useful resume position without hammering the backend. A stall keeps the
  // same interval: restarting it on every stall would never reach ten seconds
  // on a slow network, and nothing would be saved.
  const running = engineState.state === 'playing' || engineState.state === 'buffering';
  useEffect(() => {
    if (!running) return;
    const interval = setInterval(() => {
      const session = sessionRef.current;
      if (!session || session.left || session.engine !== 'started') return;
      recordEvent({kind: 'heartbeat', position_ms: readPlayback().positionMs});
      void flushProgress(session);
    }, 10_000);
    return () => clearInterval(interval);
  }, [running, recordEvent, flushProgress, readPlayback]);

  // Design doc §6.3's certification requirement: release/pause when the app
  // backgrounds. A full `engine.destroy()` (rather than just pausing) on
  // every background transition is deliberately NOT attempted here -- doing
  // that safely (re-negotiating and reloading the exact same position on
  // return to foreground, without a visible stutter or a lost resume point)
  // is real additional complexity this pass does not take on; pausing
  // already stops active decode/render work, which is the part a Fire TV
  // Stick's constrained resources actually care about moment to moment.
  const wasForegroundRef = useRef(foreground);
  useEffect(() => {
    if (wasForegroundRef.current === foreground) return;
    wasForegroundRef.current = foreground;
    if (foreground) {
      // The network may have been away with the app.
      progress.flush();
      const waiting = sessionRef.current;
      if (waiting?.startOnReturn && !waiting.left) {
        waiting.startOnReturn = false;
        // A failed start is in the engine's own error state.
        void startPlayback().catch(() => undefined);
      }
      return;
    }
    const {state} = engine.getState();
    if (state === 'playing' || state === 'buffering') void engine.pause();
    const session = sessionRef.current;
    if (session) void flushProgress(session);
  }, [foreground, engine, flushProgress, progress, startPlayback]);

  // The player is mounted for the app's whole life, but when it does go, what is playing must be saved and must stop.
  const endPlaybackRef = useRef(endPlayback);
  endPlaybackRef.current = endPlayback;
  useEffect(
    () => () => {
      if (sessionRef.current && !sessionRef.current.left) void endPlaybackRef.current();
    },
    []
  );

  const stop = useCallback((): Promise<void> => {
    // Playback stops at once; the returned promise is the awaited, bounded save (the writer keeps trying after that).
    const ended = endPlayback();
    clearActivePlayerSession();
    setVisible(false);
    setMenu(null);
    // Clearing `mediaFileId` (rather than leaving it set) is what makes a
    // later `show()` call for the SAME title negotiate a genuinely fresh
    // session instead of silently reusing the one `closeSession` just
    // closed: the negotiation's own `enabled` gate is `Boolean(mediaFileId)`,
    // so `null -> mediaFileId` is a real dependency change even when the id
    // itself is unchanged, which re-runs negotiation and produces a new
    // `session_id` the loading effect above will treat as fresh.
    wantedRef.current = null;
    setMediaFileId(null);
    loadedSessionIdRef.current = null;
    return settleWithin(ended, 4000);
  }, [endPlayback]);

  const show = useCallback((id: string, options?: PlayerLaunchOptions) => {
    // Another title replaces this one: end it now, not once the new one is negotiated (which can take long, or fail).
    if (sessionRef.current && !sessionRef.current.left && sessionRef.current.mediaFileId !== id) void endPlayback();
    setControlsVisible(true);
    setFocusedControl('play');
    setMenu(null);
    setSeekTarget(null);
    setQuality(options?.profile ? {id: options.qualityId ?? 'original', profile: options.profile} : {id: 'original'});
    wantedRef.current = id;
    setMediaFileId(id);
    setLaunchOptions(options ?? {});
    setVisible(true);
  }, [endPlayback]);

  const hide = useCallback(() => {
    setVisible(false);
    setControlsVisible(true);
  }, []);

  const isVisible = useCallback(() => visibleRef.current, []);

  useImperativeHandle(ref, () => ({show, hide, stop, isVisible}), [show, hide, stop, isVisible]);

  // ---- Controls: visibility, key handling, layered Back (docs: PLAYER-SPEC) ----------------------------------------
  const controlsRef = useRef(controlsVisible);
  controlsRef.current = controlsVisible;
  const swallowPress = useRef(false);
  const lastInputAt = useRef(Date.now());
  const qualityPillRef = useRef<View>(null);
  const playRef = useRef<View>(null);
  const keyedSinceOpen = useRef(false);
  const rootRef = useRef<View>(null);
  const subtitlesRef = useRef<View>(null);

  // Hiding the controls must not take focus away from Play: a Back with nothing focused is not delivered to the layer below.
  useEffect(() => {
    if (!visible || controlsVisible) return undefined;
    const timer = setTimeout(() => focusNode(playRef), 60);
    return () => clearTimeout(timer);
  }, [visible, controlsVisible]);

  const reveal = useCallback(() => {
    lastInputAt.current = Date.now();
    setControlsVisible(true);
  }, []);

  // Back unwinds one layer per press: an open menu closes first (its own layer), then the controls hide, then playback exits.
  useBackLayer(visible, () => {
    if (controlsRef.current) {
      // The ref moves now, not at the next render: a second Back right behind the first must find the controls hidden.
      controlsRef.current = false;
      setControlsVisible(false);
      return;
    }
    // The player leaves the route at once; the bounded save of the progress runs behind it.
    const stopped = stop();
    onClose?.();
    void stopped;
  });

  // The parity driver reads whether the quality, audio or subtitles panel (the web's .player-quality-menu) is open.
  useEffect(() => {
    reportQuery('playerMenu', menu === 'quality' || menu === 'subtitles' || menu === 'audio' ? menu : null);
    return () => reportQuery('playerMenu', null);
  }, [menu]);

  // Auto-hide after about five seconds without input while playing; never while paused or with a menu open.
  useEffect(() => {
    if (!visible || !controlsVisible || menu !== null || engineState.state !== 'playing' || seekTarget !== null) return undefined;
    const timer = setInterval(() => {
      if (Date.now() - lastInputAt.current >= 5000) setControlsVisible(false);
    }, 500);
    return () => clearInterval(timer);
  }, [visible, controlsVisible, menu, engineState.state, seekTarget]);

  // The page under the player stays mounted and focusable: put focus on Play once the controls are up (the focus guide traps the D-pad).
  useEffect(() => {
    if (!visible) return undefined;
    // The engine can place focus on another control while the row mounts: retry until Play really holds it.
    nativeControl.current = null;
    keyedSinceOpen.current = false;
    // The engine can also move focus later (the first focusable to mount wins): until the first key, Play takes it back.
    const timer = setInterval(() => {
      if (keyedSinceOpen.current || nativeControl.current === 'play') return;
      focusNode(playRef);
    }, 150);
    const stopTimer = setTimeout(() => clearInterval(timer), 8000);
    return () => {
      clearInterval(timer);
      clearTimeout(stopTimer);
    };
  }, [visible]);

  const togglePlay = useCallback(() => {
    // A failed start is in the engine's own error state.
    void (engineState.state === 'playing' ? engine.pause() : startPlayback().catch(() => undefined));
  }, [engine, engineState.state, startPlayback]);

  const stepSeek = useCallback(
    (direction: 1 | -1, fromKey: boolean) => {
      // While the next title loads, the engine still holds the previous one's position: a skip would land there.
      const session = sessionRef.current;
      if (!session || session.left || session.mediaFileId !== mediaFileId || !hasEngine(session)) return;
      const now = Date.now();
      const streak = seekStreak.current;
      streak.count = now - streak.at < 350 ? streak.count + 1 : 0;
      streak.at = now;
      const step = fromKey ? 10 * Math.min(6, 1 + Math.floor(streak.count / 4)) : 10;
      const {positionMs, durationMs} = readPlayback();
      const duration = durationMs / 1000;
      const base = pendingSeek.current ?? positionMs / 1000;
      const next = Math.max(0, Math.min(duration > 0 ? duration : Number.MAX_SAFE_INTEGER, base + direction * step));
      pendingSeek.current = next;
      setSeekTarget(next);
      if (seekTimer.current) clearTimeout(seekTimer.current);
      seekTimer.current = setTimeout(commitSeek, 450);
    },
    [commitSeek, mediaFileId, readPlayback],
  );
  useEffect(
    () => () => {
      if (seekTimer.current) clearTimeout(seekTimer.current);
    },
    [],
  );

  useRemoteKey((key) => {
    if (!visible) return;
    keyedSinceOpen.current = true;
    // The dedicated Play/Pause key always toggles playback and shows the controls.
    if (key === 'playPause') {
      reveal();
      togglePlay();
      return;
    }
    if (key === 'skipForward' || key === 'skipBackward') {
      reveal();
      stepSeek(key === 'skipForward' ? 1 : -1, true);
      return;
    }
    if (key === 'back' || key === 'menu') return;
    // The first input with the controls hidden only reveals them: it must not pause, seek or activate anything.
    if (!controlsRef.current) {
      // The native focus engine still walks on this key although the controls are hidden; the web keeps focus where it was.
      setTimeout(() => focusNode(playRef), 60);
      swallowPress.current = true;
      setTimeout(() => {
        swallowPress.current = false;
      }, 400);
      reveal();
      return;
    }
    reveal();
    // The web's Down from the seek bar focuses Play (the row's first control), not the nearest view below.
    if (focusedControl === 'scrubber' && menu === null && key === 'down') setTimeout(() => focusNode(playRef), 40);
    if (focusedControl === 'scrubber' && menu === null && (key === 'left' || key === 'right')) stepSeek(key === 'right' ? 1 : -1, true);
    if (focusedControl === 'volume' && menu === null && (key === 'left' || key === 'right')) stepVolume(key === 'right' ? 1 : -1);
  });

  const guarded = useCallback((action: () => void) => () => {
    if (swallowPress.current) {
      swallowPress.current = false;
      return;
    }
    action();
  }, []);

  const closeMenu = useCallback(() => {
    const opener = menu;
    setMenu(null);
    // Focus returns to the control that opened the menu.
    setTimeout(() => focusNode(opener === 'quality' ? qualityPillRef : opener === 'subtitles' ? subtitlesRef : playRef), 50);
  }, [menu]);

  const selectQuality = useCallback(
    (option: PlaybackQualityOption) => {
      setMenu(null);
      if (option.id === quality.id) return;
      // A new quality is a new negotiation: the player reloads at the position it is at by then.
      setQuality({id: option.id, profile: option.profile ?? undefined});
      setTimeout(() => focusNode(qualityPillRef), 50);
    },
    [quality.id],
  );

  // The queue: previous and next play the neighbours of the current file; a single title has neither.
  const queue = launchOptions.queue ?? [];
  const queueIndex = mediaFileId ? queue.findIndex((entry) => entry.mediaFileId === mediaFileId) : -1;
  const hasPrev = queueIndex > 0;
  const hasNext = queueIndex >= 0 && queueIndex < queue.length - 1;
  const playQueueItem = useCallback(
    (index: number) => {
      const entry = queue[index];
      if (!entry) return;
      show(entry.mediaFileId, {queue, title: entry.title});
    },
    [queue, show],
  );
  // As the web does for HLS: the audio list is the one the server negotiated (source tracks plus any dub), labelled the web's way.
  const sourceAudio = negotiation.status === 'ready' ? negotiation.data.audio_tracks : [];
  const audioTracks: {id: string; label: string; language?: string | null}[] =
    sourceAudio.length > 0
      ? sourceAudio.map((track) => ({id: track.id, label: audioTrackLabel({label: track.label, language: track.language, codec: track.codec_label?.trim() || audioCodecName(track.codec), channels: track.channels}), language: track.language}))
      : engineState.audioTracks;
  // Only a track the engine knows can change during playback; any other choice belongs to the title's playback settings.
  const canSwitchAudio = (id: string | null) => engineState.audioTracks.some((track) => track.id === id);
  const negotiatedAudioId = sourceAudio.length > 0 ? (negotiation.status === 'ready' ? negotiation.data.selected_audio_track_id : null) ?? sourceAudio[0].id : engineState.selectedAudioTrackId;
  const selectedAudioId = audioTracks.some((track) => track.id === engineState.selectedAudioTrackId) ? engineState.selectedAudioTrackId : negotiatedAudioId;
  const audioLabel = audioTracks.length > 0 ? audioTracks.find((track) => track.id === selectedAudioId)?.label ?? audioTracks[0].label : null;
  const stepVolume = useCallback(
    (direction: 1 | -1) => {
      engine.setMuted(false);
      engine.setVolume(Math.round((engineState.volume + direction * 0.05) * 100) / 100);
    },
    [engine, engineState.volume],
  );

  const qualityOptions = negotiation.status === 'ready' ? negotiation.data.quality_options : [];
  const selectedQualityId = negotiation.status === 'ready' ? negotiation.data.selected_quality_id : quality.id;
  const qualityLabel =
    selectedQualityId === 'original' ? originalLabel(qualityOptions.find((option) => option.id === 'original')) : qualityOptions.find((option) => option.id === selectedQualityId)?.label ?? 'Original';

  if (!visible) return null;

  const videoPlayer = engine.getVideoPlayer();
  const isBuffering = engineState.state === 'loading' || engineState.state === 'buffering';
  const negotiationFailed = negotiation.status === 'error';
  const hasFatalError = engineState.state === 'error' && Boolean(engineState.error?.fatal);

  return (
    <View ref={rootRef} style={styles.root}>
      {videoPlayer ? <VegaVideoSurface videoPlayer={videoPlayer} style={styles.surface} mediaControlFocus={false} /> : null}

      {showSpinner({
        negotiation: negotiation.status,
        buffering: isBuffering,
        failed: negotiationFailed || hasFatalError,
      }) ? (
        <View style={styles.centeredOverlay}>
          <ActivityIndicator color={colour.focusRing} size="large" />
        </View>
      ) : null}

      {negotiationFailed || hasFatalError ? (
        <View style={styles.centeredOverlay}>
          <Text style={styles.errorTitle}>{t('pages.player.couldNotStart')}</Text>
          <Text style={styles.errorMessage}>
            {negotiationFailed
              ? negotiationErrorText(negotiation.status === 'error' ? negotiation.message : '')
              : FIRE_TV_PLAYER_COPY[language].decodeError}
          </Text>
          <View style={{flexDirection: 'row'}}>
            {qualityOptions.length > 1 ? (
              <Pressable accessibilityRole="button" style={[styles.backButton, {marginRight: sw(16)}]} onPress={() => setMenu('quality')} hasTVPreferredFocus>
                <Text style={styles.backButtonLabel}>{t('components.player.controls.qualityHeading')}</Text>
              </Pressable>
            ) : null}
            <Pressable accessibilityRole="button" style={styles.backButton} onPress={() => void stop().then(() => onClose?.())} hasTVPreferredFocus={qualityOptions.length <= 1}>
              <Text style={styles.backButtonLabel}>{t('pages.player.close')}</Text>
            </Pressable>
          </View>
        </View>
      ) : null}

      <TvFocusScope autoFocus trap={['up', 'down', 'left', 'right']} style={StyleSheet.absoluteFill}>
        <DarkSurface>
        <PlayerChrome
          visible={controlsVisible}
          playing={engineState.state === 'playing'}
          positionSeconds={engineState.currentTimeSeconds}
          durationSeconds={engineState.durationSeconds}
          bufferedSeconds={engineState.bufferedSeconds}
          seekTargetSeconds={seekTarget}
          qualityLabel={qualityLabel}
          hasSubtitles={engineState.subtitleTracks.length > 0}
          subtitlesOn={engineState.selectedSubtitleTrackId !== null}
          focused={focusedControl}
          onFocusControl={(control) => {
            nativeControl.current = control;
            // Focus that moves while the controls are hidden is the engine walking on the revealing key: Play keeps it, as on the web.
            if (!controlsRef.current && control !== 'play') setTimeout(() => focusNode(playRef), 60);
            setFocusedControl(control);
            // Focus put back on Play while the controls are hidden must not raise them again (the next Back would only hide them once more); keys reveal on their own.
            if (controlsRef.current) reveal();
          }}
          onTogglePlay={guarded(togglePlay)}
          onClose={guarded(() => void stop().then(() => onClose?.()))}
          onOpenQuality={guarded(() => setMenu('quality'))}
          onOpenSubtitles={guarded(() => setMenu('subtitles'))}
          volume={engineState.volume}
          muted={engineState.muted}
          hasPrev={hasPrev}
          hasNext={hasNext}
          onPrev={guarded(() => playQueueItem(queueIndex - 1))}
          onNext={guarded(() => playQueueItem(queueIndex + 1))}
          onToggleMute={guarded(() => engine.setMuted(!engineState.muted))}
          audioLabel={audioLabel}
          onOpenAudio={guarded(() => setMenu('audio'))}
          queueCount={Math.max(1, queue.length)}
          onOpenPlaylist={guarded(() => setMenu('playlist'))}
          onOpenInfo={guarded(() => setMenu('info'))}
          onOpenCast={guarded(() => setMenu('cast'))}
          onToggleFullscreen={guarded(() => setControlsVisible(false))}
          qualityRef={qualityPillRef}
          playRef={playRef}
          subtitlesRef={subtitlesRef}
        />
        </DarkSurface>
      </TvFocusScope>

      {menu === 'quality' ? <QualityMenu options={qualityOptions} selectedId={selectedQualityId} onSelect={selectQuality} onClose={closeMenu} /> : null}
      {menu === 'subtitles' ? (
        <Sheet title={t('components.player.controls.subtitlesHeading')} onClose={closeMenu}>
          <SheetOption
            label={t('components.player.controls.off')}
            selected={engineState.selectedSubtitleTrackId === null}
            hasTVPreferredFocus={engineState.selectedSubtitleTrackId === null}
            onPress={() => {
              void engine.selectSubtitleTrack(null);
              closeMenu();
            }}
          />
          {engineState.subtitleTracks.map((track) => (
            <SheetOption
              key={track.id}
              label={track.label}
              detail={track.language}
              selected={engineState.selectedSubtitleTrackId === track.id}
              hasTVPreferredFocus={engineState.selectedSubtitleTrackId === track.id}
              onPress={() => {
                void engine.selectSubtitleTrack(track.id);
                closeMenu();
              }}
            />
          ))}
        </Sheet>
      ) : null}
      {menu === 'audio' ? (
        <Sheet title={t('components.player.controls.audioHeading')} onClose={closeMenu}>
          {audioTracks.map((track) => (
            <SheetOption
              key={track.id}
              label={track.label}
              detail={selectedAudioId === track.id || canSwitchAudio(track.id) ? track.language ?? undefined : "Choose this track in the title's playback settings"}
              selected={selectedAudioId === track.id}
              hasTVPreferredFocus={selectedAudioId === track.id}
              onPress={() => {
                if (canSwitchAudio(track.id)) void engine.selectAudioTrack(track.id);
                closeMenu();
              }}
            />
          ))}
        </Sheet>
      ) : null}
      {menu === 'playlist' ? (
        <Sheet title={t('components.player.surface.playlistAriaLabel')} onClose={closeMenu}>
          {(queue.length > 0 ? queue : [{mediaFileId: mediaFileId ?? '', title: launchOptions.title ?? t('pages.player.nowPlaying')}]).map((entry, index) => (
            <SheetOption
              key={`${entry.mediaFileId}-${index}`}
              label={entry.title}
              selected={index === Math.max(0, queueIndex)}
              hasTVPreferredFocus={index === Math.max(0, queueIndex)}
              onPress={() => {
                setMenu(null);
                if (index !== queueIndex && queue.length > 0) playQueueItem(index);
              }}
            />
          ))}
        </Sheet>
      ) : null}
      {menu === 'info' ? (
        <Sheet title="Info and playback health" onClose={closeMenu}>
          <SheetOption label={`State: ${engineState.state}`} onPress={closeMenu} hasTVPreferredFocus />
          <SheetOption label={`Position: ${formatClock(engineState.currentTimeSeconds)} of ${formatClock(engineState.durationSeconds)}`} onPress={closeMenu} />
          <SheetOption label={`Buffered to: ${formatClock(engineState.bufferedSeconds)}`} onPress={closeMenu} />
          <SheetOption label={t('components.player.controls.qualityButtonLabel', {label: qualityLabel})} onPress={closeMenu} />
          <SheetOption label={`${t('components.player.controls.volume')}: ${engineState.muted ? t('components.player.controls.mute') : `${Math.round(engineState.volume * 100)}%`}`} onPress={closeMenu} />
        </Sheet>
      ) : null}
      {menu === 'cast' ? (
        <Sheet title={t('components.player.cast.button')} onClose={closeMenu}>
          <SheetOption label={FIRE_TV_PLAYER_COPY[language].castUnavailable} onPress={closeMenu} hasTVPreferredFocus />
        </Sheet>
      ) : null}
    </View>
  );
});

const styles = StyleSheet.create({
  root: {
    ...StyleSheet.absoluteFillObject,
    // The web's player page is black behind the video.
    backgroundColor: '#000000',
  },
  surface: {
    ...StyleSheet.absoluteFillObject,
  },
  centeredOverlay: {
    ...StyleSheet.absoluteFillObject,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: sw(80),
  },
  errorTitle: {
    color: colour.ink,
    fontSize: sh(28),
    lineHeight: Math.round(sh(28) * 1.35),
    fontWeight: '700',
    marginBottom: sh(8),
  },
  errorMessage: {
    color: colour.inkSoft,
    fontSize: sh(18),
    lineHeight: Math.round(sh(18) * 1.4),
    textAlign: 'center',
    marginBottom: sh(24),
  },
  backButton: {
    paddingVertical: sh(10),
    paddingHorizontal: sw(24),
    borderRadius: 8,
    backgroundColor: colour.surfaceStrong,
  },
  backButtonLabel: {
    color: colour.ink,
    lineHeight: Math.round(sh(16) * 1.4),
  },
  transportBarHidden: {
    opacity: 0,
  },
  transportBar: {
    position: 'absolute',
    left: 0,
    right: 0,
    bottom: 0,
    paddingHorizontal: sw(56),
    paddingVertical: sh(28),
    backgroundColor: 'rgba(21, 19, 21, 0.72)',
  },
  title: {
    color: colour.ink,
    fontSize: sh(20),
    fontWeight: '600',
    marginBottom: sh(12),
  },
  transportRow: {
    flexDirection: 'row',
    alignItems: 'center',
  },
  transportButton: {
    paddingVertical: sh(10),
    paddingHorizontal: sw(18),
    borderRadius: 8,
    backgroundColor: colour.surfaceStrong,
    marginRight: sw(12),
  },
  transportButtonLabel: {
    color: colour.ink,
  },
  clock: {
    color: colour.inkSoft,
    marginLeft: 'auto',
  },
});
