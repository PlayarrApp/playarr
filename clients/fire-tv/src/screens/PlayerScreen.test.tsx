/**
 * What the player saves, and to which title, on every way out of playback: Back, a switch to another title, the app going
 * to the background, an unmount, a dead network. The engine is a fake over the shared `BasePlaybackEngine`; everything
 * between it and the API client is the real screen.
 */
import * as React from 'react';
import {act, create, type ReactTestRenderer} from 'react-test-renderer';
import {BasePlaybackEngine, type PlaybackEngineState, type PlaybackSource} from '@playarr-tv/player-core';

class FakeEngine extends BasePlaybackEngine {
  loads: PlaybackSource[] = [];
  plays = 0;
  /** When set, `load()` waits for it after reporting "loading". */
  loadGate: Promise<void> | null = null;
  async load(source: PlaybackSource): Promise<void> {
    this.loads.push(source);
    this.setState({state: 'loading', currentTimeSeconds: source.startPositionSeconds ?? 0});
    if (this.loadGate) await this.loadGate;
    this.setState({state: 'ready'});
  }
  /** When set, `play()` waits for it before reporting "playing", like the native player. */
  playGate: Promise<void> | null = null;
  async play(): Promise<void> {
    this.plays += 1;
    if (this.playGate) await this.playGate;
    this.setState({state: 'playing'});
  }
  async pause(): Promise<void> {
    this.setState({state: 'paused'});
  }
  async seek(positionSeconds: number): Promise<void> {
    this.setState({currentTimeSeconds: positionSeconds});
  }
  setVolume(volume: number): void {
    this.setState({volume});
  }
  setMuted(muted: boolean): void {
    this.setState({muted});
  }
  async selectAudioTrack(): Promise<void> {}
  async addExternalSubtitleTracks(): Promise<void> {}
  async selectSubtitleTrack(): Promise<void> {}
  async destroy(): Promise<void> {}
  setAuthHeaderProvider(): void {}
  setPlaybackSessionId(): void {}
  setDurationHint(seconds: number): void {
    this.setState({durationSeconds: seconds});
  }
  getVideoPlayer(): null {
    return null;
  }
  emit(patch: Partial<PlaybackEngineState>): void {
    this.setState(patch);
  }
}

let mockEngine: FakeEngine;
let mockClient: ReturnType<typeof fakeClient>;
let mockBack: (() => void) | null = null;
let mockKey: ((key: string) => void) | null = null;
let mockForeground = true;

jest.mock('../platform/media/VegaPlaybackEngine', () => ({getSharedVegaPlaybackEngine: () => mockEngine}));
jest.mock('../platform/media/VegaVideoSurface', () => ({VegaVideoSurface: () => null}));
jest.mock('../platform', () => ({
  useAppForeground: () => mockForeground,
  useRemoteKey: (onKey: (key: string) => void) => {
    mockKey = onKey;
  },
}));
jest.mock('../platform/focus', () => ({TvFocusScope: ({children}: {children?: unknown}) => children, focusNode: jest.fn()}));
jest.mock('../player/PlayerChrome', () => ({PlayerChrome: () => null}));
jest.mock('../player/QualityMenu', () => ({QualityMenu: () => null, originalLabel: () => 'Original'}));
jest.mock('../tv/Sheet', () => ({Sheet: () => null, SheetOption: () => null}));
jest.mock('../theme/ThemeProvider', () => ({DarkSurface: ({children}: {children?: unknown}) => children}));
jest.mock('../api/client', () => ({clientForProfile: () => mockClient}));
jest.mock('../auth/session', () => ({ensureFireTvAccessToken: jest.fn(async () => 'token')}));
jest.mock('../api/ApiClientProvider', () => ({useApiClient: () => mockClient}));
jest.mock('../navigation/backPolicy', () => ({
  useBackLayer: (active: boolean, onBack: () => void) => {
    mockBack = active ? onBack : null;
  },
}));

import {LanguageProvider} from '../i18n/LanguageProvider';
import {PlayerScreen, type PlayerScreenHandle} from './PlayerScreen';

interface Save {
  id: string;
  positionMs: number;
  completed: boolean;
}

function fakeClient() {
  const saves: Save[] = [];
  let sessions = 0;
  return {
    saves,
    getPlaybackInfo: jest.fn(async (id: string): Promise<unknown> => ({
      session_id: `${id}-session-${++sessions}`,
      url: `/stream/${id}`,
      mime_type: 'application/x-mpegurl',
      duration_ms: 3_600_000,
      subtitle_tracks: [],
      audio_tracks: [],
      quality_options: [],
      selected_quality_id: 'original',
    })),
    getWatchProgress: jest.fn(async (id: string): Promise<unknown> => ({media_file_id: id, state: 'unseen', position_ms: 0})),
    updateWatchProgress: jest.fn(async (id: string, update: {positionMs: number; completed: boolean}): Promise<unknown> => {
      saves.push({id, positionMs: update.positionMs, completed: update.completed});
      return {};
    }),
    recordPlaybackEvent: jest.fn(async () => undefined),
    resolveUrl: (path: string) => `http://server.example.com${path}`,
  };
}

const settle = async (): Promise<void> => {
  for (let i = 0; i < 20; i += 1) await Promise.resolve();
};

describe('PlayerScreen watch progress', () => {
  let renderer: ReactTestRenderer | null = null;
  const ref = React.createRef<PlayerScreenHandle>();
  const render = async (): Promise<void> => {
    await act(async () => {
      if (renderer) renderer.update(<LanguageProvider><PlayerScreen ref={ref} /></LanguageProvider>);
      else renderer = create(<LanguageProvider><PlayerScreen ref={ref} /></LanguageProvider>);
      await settle();
    });
  };
  const run = (body: () => void): Promise<void> =>
    act(async () => {
      body();
      await settle();
    });
  /** Two presses: the first hides the controls, the second leaves the player. */
  const pressBack = (): Promise<void> =>
    run(() => {
      mockBack?.();
      mockBack?.();
    });
  const playTo = async (id: string, seconds: number): Promise<void> => {
    await run(() => ref.current!.show(id));
    await run(() => mockEngine.emit({currentTimeSeconds: seconds}));
  };

  beforeEach(async () => {
    jest.useFakeTimers();
    jest.setSystemTime(new Date('2026-10-07T12:00:00Z'));
    mockEngine = new FakeEngine();
    mockClient = fakeClient();
    mockForeground = true;
    await render();
  });

  afterEach(() => {
    act(() => renderer?.unmount());
    renderer = null;
    jest.useRealTimers();
  });

  it('saves the last position on Back', async () => {
    await playTo('file-a', 120);
    await pressBack();
    expect(ref.current!.isVisible()).toBe(false);
    expect(mockClient.saves[mockClient.saves.length - 1]).toEqual({id: 'file-a', positionMs: 120_000, completed: false});
  });

  it('saves the position a pending seek was heading for when Back beats the seek', async () => {
    await playTo('file-a', 120);
    await run(() => mockKey?.('skipForward'));
    await pressBack();
    expect(mockClient.saves[mockClient.saves.length - 1]?.positionMs).toBe(130_000);
  });

  it('saves the old title, never the new one, when another title replaces it', async () => {
    await playTo('file-a', 300);
    await run(() => ref.current!.show('file-b'));
    expect(mockClient.saves).toEqual([{id: 'file-a', positionMs: 300_000, completed: false}]);
  });

  it('never writes the old position to the new title when Back comes before the new title is negotiated', async () => {
    await playTo('file-a', 300);
    mockClient.getPlaybackInfo.mockImplementation(() => new Promise(() => undefined));
    await run(() => ref.current!.show('file-b'));
    await pressBack();
    expect(mockClient.saves.filter((save) => save.id === 'file-b')).toEqual([]);
    expect(mockClient.saves[mockClient.saves.length - 1]).toEqual({id: 'file-a', positionMs: 300_000, completed: false});
  });

  it('does not start playback behind the page when Back comes while the resume point loads', async () => {
    let answer: (value: unknown) => void = () => undefined;
    mockClient.getWatchProgress.mockImplementation(() => new Promise((resolve) => (answer = resolve)));
    await run(() => ref.current!.show('file-a'));
    await pressBack();
    await run(() => answer({state: 'part_watched', position_ms: 60_000}));
    expect(mockEngine.loads).toEqual([]);
    expect(mockEngine.plays).toBe(0);
  });

  it('does not start playback behind the page when Back comes while the stream loads', async () => {
    let open: () => void = () => undefined;
    mockEngine.loadGate = new Promise((resolve) => (open = resolve));
    await run(() => ref.current!.show('file-a'));
    await pressBack();
    await run(() => open());
    expect(mockEngine.plays).toBe(0);
    expect(mockClient.saves).toEqual([]);
  });

  it('keeps saving while the stream stalls more often than the heartbeat', async () => {
    await playTo('file-a', 60);
    for (let i = 1; i <= 4; i += 1) {
      await run(() => mockEngine.emit({state: 'buffering'}));
      await run(() => mockEngine.emit({state: 'playing', currentTimeSeconds: 60 + i * 4}));
      await run(() => jest.advanceTimersByTime(4000));
    }
    expect(mockClient.saves.length).toBeGreaterThan(0);
  });

  it('pauses and saves when the app goes to the background while the stream stalls', async () => {
    await playTo('file-a', 90);
    await run(() => mockEngine.emit({state: 'buffering'}));
    mockForeground = false;
    await render();
    expect(mockEngine.getState().state).toBe('paused');
    expect(mockClient.saves[mockClient.saves.length - 1]).toEqual({id: 'file-a', positionMs: 90_000, completed: false});
  });

  it('saves when the player unmounts', async () => {
    await playTo('file-a', 45);
    await run(() => renderer?.unmount());
    renderer = null;
    expect(mockClient.saves[mockClient.saves.length - 1]).toEqual({id: 'file-a', positionMs: 45_000, completed: false});
  });

  it('retries a final save the network dropped', async () => {
    await playTo('file-a', 200);
    mockClient.updateWatchProgress.mockRejectedValueOnce(new TypeError('Network request failed'));
    await pressBack();
    expect(mockClient.saves).toEqual([]);
    await run(() => jest.advanceTimersByTime(5000));
    expect(mockClient.saves).toEqual([{id: 'file-a', positionMs: 200_000, completed: false}]);
  });

  it('resumes from a position that has not reached the server yet', async () => {
    await playTo('file-a', 200);
    mockClient.updateWatchProgress.mockImplementation(() => new Promise(() => undefined));
    await pressBack();
    await run(() => ref.current!.show('file-a'));
    expect(mockEngine.loads[mockEngine.loads.length - 1]?.startPositionSeconds).toBe(200);
  });

  it('marks a finished title watched after the pause that precedes the end, in that order', async () => {
    await playTo('file-a', 3599);
    let release: () => void = () => undefined;
    mockClient.updateWatchProgress.mockImplementationOnce(async (id, update) => {
      await new Promise<void>((resolve) => (release = resolve));
      mockClient.saves.push({id, positionMs: update.positionMs, completed: update.completed});
      return {};
    });
    await run(() => mockEngine.emit({state: 'paused'}));
    await run(() => mockEngine.emit({state: 'ended', currentTimeSeconds: 3600}));
    await run(() => release());
    expect(mockClient.saves.map((save) => save.completed)).toEqual([false, true]);
  });

  const lastSave = () => mockClient.saves[mockClient.saves.length - 1];

  it('keeps saving a title replayed after its end, and leaves it watched when it is not', async () => {
    await playTo('file-a', 3600);
    await run(() => mockEngine.emit({state: 'ended'}));
    expect(lastSave()).toEqual({id: 'file-a', positionMs: 3_600_000, completed: true});
    const saved = mockClient.saves.length;
    await run(() => mockEngine.emit({state: 'playing', currentTimeSeconds: 500}));
    await run(() => jest.advanceTimersByTime(10_000));
    expect(mockClient.saves.length).toBeGreaterThan(saved);
    await run(() => mockEngine.emit({currentTimeSeconds: 700}));
    await pressBack();
    expect(lastSave()).toEqual({id: 'file-a', positionMs: 700_000, completed: false});
  });

  it('does not undo "watched" when Back follows the end', async () => {
    await playTo('file-a', 3600);
    await run(() => mockEngine.emit({state: 'ended'}));
    await pressBack();
    expect(mockClient.saves).toEqual([{id: 'file-a', positionMs: 3_600_000, completed: true}]);
  });

  it('keeps saving a stream that recovers from an error', async () => {
    await playTo('file-a', 100);
    await run(() => mockEngine.emit({state: 'error', error: {code: 'NETWORK', message: 'lost'} as never}));
    await run(() => mockEngine.emit({state: 'playing', error: undefined, currentTimeSeconds: 900}));
    await pressBack();
    expect(lastSave()).toEqual({id: 'file-a', positionMs: 900_000, completed: false});
  });

  it('starts the new title although the old stream fails while the new one is prepared', async () => {
    await playTo('file-a', 100);
    let answer: (value: unknown) => void = () => undefined;
    mockClient.getWatchProgress.mockImplementation(() => new Promise((resolve) => (answer = resolve)));
    await run(() => ref.current!.show('file-b'));
    await run(() => mockEngine.emit({state: 'error', error: {code: 'VEGA_LOAD', message: 'interrupted'} as never}));
    const plays = mockEngine.plays;
    await run(() => answer({state: 'unseen', position_ms: 0}));
    expect(mockEngine.plays).toBe(plays + 1);
    await run(() => mockEngine.emit({currentTimeSeconds: 30}));
    await pressBack();
    expect(lastSave()).toEqual({id: 'file-b', positionMs: 30_000, completed: false});
  });

  it('ignores a skip while the next title is prepared', async () => {
    await playTo('file-a', 3000);
    let answer: (value: unknown) => void = () => undefined;
    mockClient.getWatchProgress.mockImplementation(() => new Promise((resolve) => (answer = resolve)));
    await run(() => ref.current!.show('file-b'));
    await run(() => mockKey?.('skipForward'));
    await run(() => answer({state: 'unseen', position_ms: 0}));
    await run(() => jest.advanceTimersByTime(1000));
    expect(mockEngine.getState().currentTimeSeconds).toBe(0);
  });

  it('does not start in the background, and starts when the viewer returns', async () => {
    let open: () => void = () => undefined;
    mockEngine.loadGate = new Promise((resolve) => (open = resolve));
    await run(() => ref.current!.show('file-a'));
    mockForeground = false;
    await render();
    await run(() => open());
    expect(mockEngine.plays).toBe(0);
    mockForeground = true;
    await render();
    expect(mockEngine.plays).toBe(1);
  });

  it('stays paused when the Home key or Back comes while Play is still starting', async () => {
    for (const leave of ['home', 'back'] as const) {
      await playTo('file-a', 100);
      await run(() => mockEngine.emit({state: 'paused'}));
      let started: () => void = () => undefined;
      mockEngine.playGate = new Promise((resolve) => (started = resolve));
      await run(() => mockKey?.('playPause'));
      if (leave === 'home') {
        mockForeground = false;
        await render();
      } else await pressBack();
      await run(() => started());
      expect([leave, mockEngine.getState().state]).toEqual([leave, 'paused']);
      mockEngine.playGate = null;
      mockForeground = true;
      await render();
      await run(() => void ref.current!.stop());
    }
  });

  it('stays paused when the viewer leaves again while a held-back start is under way', async () => {
    let open: () => void = () => undefined;
    let started: () => void = () => undefined;
    mockEngine.loadGate = new Promise((resolve) => (open = resolve));
    mockEngine.playGate = new Promise((resolve) => (started = resolve));
    await run(() => ref.current!.show('file-a'));
    mockForeground = false;
    await render();
    await run(() => open());
    mockForeground = true;
    await render();
    mockForeground = false;
    await render();
    await run(() => started());
    expect(mockEngine.plays).toBe(1);
    expect(mockEngine.getState().state).toBe('paused');
  });

  it('never loads the stream of one title as another when its answer and the next choice arrive together', async () => {
    const answers = new Map<string, (value: unknown) => void>();
    mockClient.getPlaybackInfo.mockImplementation((id) => new Promise((resolve) => answers.set(id, resolve)));
    const info = (id: string) => ({session_id: `${id}-session`, url: `/stream/${id}`, mime_type: 'application/x-mpegurl', duration_ms: 3_600_000, subtitle_tracks: [], audio_tracks: [], quality_options: [], selected_quality_id: 'original'});
    // The concurrent root draws both updates in one render; the default test root would draw them one by one.
    await act(async () => {
      renderer!.unmount();
      renderer = create(<LanguageProvider><PlayerScreen ref={ref} /></LanguageProvider>, {unstable_isConcurrent: true} as never);
    });
    await run(() => ref.current!.show('file-b'));
    await act(async () => {
      answers.get('file-b')!(info('file-b'));
      await settle();
      ref.current!.show('file-c');
      await settle();
    });
    expect(mockEngine.loads).toEqual([]);
    await run(() => answers.get('file-c')!(info('file-c')));
    expect(mockEngine.loads.map((load) => load.url)).toEqual(['http://server.example.com/stream/file-c']);
  });

  it.each([
    ['a newer position from another device wins', '2026-10-07T12:30:00Z', 4800],
    ['the undelivered position wins over an older row', '2026-10-07T11:00:00Z', 200],
  ])('resumes where the title was watched last: %s', async (_name, updatedAt, expected) => {
    await playTo('file-a', 200);
    mockClient.updateWatchProgress.mockImplementation(() => new Promise(() => undefined));
    await pressBack();
    mockClient.getWatchProgress.mockResolvedValue({state: 'part_watched', position_ms: 4_800_000, updated_at: updatedAt});
    await run(() => ref.current!.show('file-a'));
    expect(mockEngine.loads[mockEngine.loads.length - 1]?.startPositionSeconds).toBe(expected);
  });

  it('resumes from the undelivered position when the server row cannot be read', async () => {
    await playTo('file-a', 200);
    mockClient.updateWatchProgress.mockImplementation(() => new Promise(() => undefined));
    await pressBack();
    mockClient.getWatchProgress.mockRejectedValue(new TypeError('Network request failed'));
    await run(() => ref.current!.show('file-a'));
    expect(mockEngine.loads[mockEngine.loads.length - 1]?.startPositionSeconds).toBe(200);
  });
});
