/**
 * Same integration posture as `LibraryScreen.test.tsx`/`SearchScreen.test.
 * tsx`: real `<ApiClientProvider>` + `useWorkDetail`/`useAsyncData`, only
 * `global.fetch` mocked, routed by URL so the three requests this screen
 * fires (`getWork`, `getWorkCredits`, `getSimilarWorks`) each get their own
 * canned response.
 */
import React from 'react';
import {act, create, type ReactTestRenderer} from 'react-test-renderer';
import {Text} from 'react-native';
import type {Work, WorkDetail} from '@playarr-tv/api-client';
import {ApiClientProvider} from '../api/ApiClientProvider';
import {LanguageProvider} from '../i18n/LanguageProvider';
import {WorkDetailScreen, type WorkDetailScreenNavigation} from './WorkDetailScreen';
import {ROUTES} from '../navigation/routes';
import {createProgressWriter} from '../lib/progressWriter';

// The screen registers no BACK policy of its own (the shell's route wrapper does), so there is nothing to mock for it.

// See LibraryScreen.test.tsx's own comment for exactly why this is needed.
(globalThis as unknown as {React: typeof React}).React = React;

const renderers: ReactTestRenderer[] = [];
function trackRenderer(renderer: ReactTestRenderer): ReactTestRenderer {
  renderers.push(renderer);
  return renderer;
}

function work(overrides: Partial<Work> & Pick<Work, 'id' | 'title'>): Work {
  return {
    added_at: '2026-01-01T00:00:00Z',
    availability: 'available',
    external_refs: [],
    genres: [],
    images: [],
    kind: 'movie',
    monitored: true,
    overview: null,
    sort_title: overrides.title,
    tags: [],
    ...overrides,
  };
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {status, headers: {'Content-Type': 'application/json'}});
}

function fakeNavigation(): WorkDetailScreenNavigation & {navigate: jest.Mock} {
  return {navigate: jest.fn()};
}

function allText(renderer: ReactTestRenderer): string {
  return renderer
    .root.findAllByType(Text)
    .map((node) => {
      const children = node.props.children;
      const fragments = Array.isArray(children) ? children : [children];
      return fragments.filter((value) => typeof value === 'string').join('');
    })
    .join(' | ');
}

/** Routes each fetched URL to a canned response, so `getWork`/`getWorkCredits`/`getSimilarWorks` each see the right shape. */
function mockDetailFetch(options: {
  work: WorkDetail | {error: string; message: string};
  credits?: unknown;
  similar?: unknown;
  browse?: unknown;
}): jest.SpyInstance {
  return jest.spyOn(global, 'fetch').mockImplementation(async (input: unknown) => {
    const url = input instanceof Request ? input.url : String(input);
    if (url.includes('/credits')) return jsonResponse(options.credits ?? {cast: [], crew: []});
    if (url.includes('/similar')) return jsonResponse(options.similar ?? []);
    if (options.browse && /\/catalog\?/.test(url)) return jsonResponse(options.browse);
    // Progress, chapters, resume plans and the watchlist lookups are not under test: empty answers keep them quiet.
    if (!/\/catalog\/[^/]+$/.test(url.split('?')[0]!)) return jsonResponse([]);
    const status = 'error' in options.work ? 404 : 200;
    return jsonResponse(options.work, status);
  });
}

async function renderDetail(navigation: WorkDetailScreenNavigation, workId = 'w1'): Promise<ReactTestRenderer> {
  let renderer!: ReactTestRenderer;
  await act(async () => {
    renderer = trackRenderer(create(
      <ApiClientProvider>
        <LanguageProvider>
          <WorkDetailScreen route={{params: {workId}}} navigation={navigation} />
        </LanguageProvider>
      </ApiClientProvider>
    ));
    await Promise.resolve();
    await Promise.resolve();
  });
  return renderer;
}

describe('WorkDetailScreen', () => {
  afterEach(() => {
    act(() => {
      for (const renderer of renderers.splice(0)) renderer.unmount();
    });
    jest.restoreAllMocks();
  });

  it('renders a movie\'s title and overview once loaded', async () => {
    mockDetailFetch({
      work: {
        available_on: [],
        children: 'Movie',
        media_file_id: 'mf-1',
        runtime_ms: 5_400_000,
        work: work({id: 'w1', title: 'The First Film', overview: 'A film about firsts.'}),
      },
    });

    const renderer = await renderDetail(fakeNavigation());

    expect(allText(renderer)).toContain('The First Film');
    expect(allText(renderer)).toContain('A film about firsts.');
    expect(allText(renderer)).toContain('Play');
  });

  it('shows an error state when the work fails to load', async () => {
    mockDetailFetch({work: {error: 'not_found', message: 'No such work.'}});

    const renderer = await renderDetail(fakeNavigation());

    expect(allText(renderer)).toContain('This title could not be loaded');
  });

  it('lists the playable episodes of a series under their season', async () => {
    mockDetailFetch({
      work: {
        available_on: [],
        children: {
          Series: [
            {
              season: {
                availability: 'available',
                id: 'season-1',
                monitored: true,
                overview: null,
                season_number: 1,
                series_work_id: 'w2',
                title: null,
              },
              episodes: [
                {
                  episode: {
                    availability: 'available',
                    episode_number: 1,
                    id: 'ep-1',
                    images: [],
                    monitored: true,
                    overview: null,
                    runtime_minutes: 42,
                    season_id: 'season-1',
                    title: 'Pilot',
                  },
                  media_file_id: 'mf-ep-1',
                  runtime_ms: 2_520_000,
                },
                {
                  episode: {
                    availability: 'available',
                    episode_number: 2,
                    id: 'ep-2',
                    images: [],
                    monitored: true,
                    overview: null,
                    runtime_minutes: 40,
                    season_id: 'season-1',
                    title: 'Second Episode',
                  },
                  media_file_id: null,
                  runtime_ms: null,
                },
              ],
            },
          ],
        },
        media_file_id: null,
        runtime_ms: null,
        work: work({id: 'w2', title: 'A Series', kind: 'series'}),
      },
    });

    const renderer = await renderDetail(fakeNavigation(), 'w2');

    expect(allText(renderer)).toContain('Season 1');
    expect(allText(renderer)).toContain('Pilot');
    // An episode with no file is not playable, so the season track leaves it out (the web's `playableEpisodes`).
    expect(allText(renderer)).not.toContain('Second Episode');
  });

  it('opens a similar title on the correct detail screen by kind', async () => {
    mockDetailFetch({
      work: {
        available_on: [],
        children: 'Movie',
        media_file_id: 'mf-1',
        runtime_ms: 5_400_000,
        work: work({id: 'w1', title: 'The First Film'}),
      },
      similar: [work({id: 'w3', title: 'A Related Film'})],
    });
    const navigation = fakeNavigation();

    const renderer = await renderDetail(navigation);
    await act(async () => {
      renderer.root.findByProps({accessibilityLabel: 'Open A Related Film'}).props.onPress();
    });

    expect(navigation.navigate).toHaveBeenCalledWith(ROUTES.workDetail, {workId: 'w3'});
  });

  it('falls back to library titles ranked by shared genre when the server has no similar titles', async () => {
    mockDetailFetch({
      work: {
        available_on: [],
        children: 'Movie',
        media_file_id: 'mf-1',
        runtime_ms: 5_400_000,
        work: work({id: 'w1', title: 'The First Film', genres: ['Drama']}),
      },
      browse: {items: [work({id: 'w1', title: 'The First Film'}), work({id: 'w4', title: 'Same Genre Film', genres: ['Drama']})], total: 2},
    });

    const renderer = await renderDetail(fakeNavigation());

    expect(renderer.root.findAllByProps({accessibilityLabel: 'Open Same Genre Film'}).length).toBeGreaterThan(0);
    expect(renderer.root.findAllByProps({accessibilityLabel: 'Open The First Film'}).filter((node) => typeof node.props.onPress === 'function')).toHaveLength(0);
  });

  it('calls onPlay with the movie\'s media file id when Play is pressed', async () => {
    mockDetailFetch({
      work: {
        available_on: [],
        children: 'Movie',
        media_file_id: 'mf-1',
        runtime_ms: 5_400_000,
        work: work({id: 'w1', title: 'The First Film'}),
      },
    });
    const onPlay = jest.fn();

    let renderer!: ReactTestRenderer;
    await act(async () => {
      renderer = trackRenderer(create(
        <ApiClientProvider>
          <LanguageProvider>
            <WorkDetailScreen route={{params: {workId: 'w1'}}} navigation={fakeNavigation()} onPlay={onPlay} />
          </LanguageProvider>
        </ApiClientProvider>
      ));
      await Promise.resolve();
      await Promise.resolve();
    });

    act(() => {
      renderer.root.findByProps({accessibilityLabel: 'Play The First Film'}).props.onPress();
    });

    expect(onPlay).toHaveBeenCalledWith('mf-1', {title: 'The First Film'});
  });

  it('shows a loading indicator before the work resolves', async () => {
    let resolveFetch!: (response: Response) => void;
    jest.spyOn(global, 'fetch').mockImplementation(
      () =>
        new Promise<Response>((resolve) => {
          resolveFetch = resolve;
        })
    );

    let renderer!: ReactTestRenderer;
    await act(async () => {
      renderer = trackRenderer(create(
        <ApiClientProvider>
          <LanguageProvider>
            <WorkDetailScreen route={{params: {workId: 'w1'}}} navigation={fakeNavigation()} />
          </LanguageProvider>
        </ApiClientProvider>
      ));
      await Promise.resolve();
    });

    expect(allText(renderer)).toContain('Loading');

    await act(async () => {
      resolveFetch(
        jsonResponse({
          available_on: [],
          children: 'Movie',
          media_file_id: null,
          runtime_ms: null,
          work: work({id: 'w1', title: 'The First Film'}),
        })
      );
    });
  });

  /** What the shell's player does when a title closes: its last position reaches the server. */
  async function finishPlayback(): Promise<void> {
    await act(async () => {
      const writer = createProgressWriter({send: async () => ({}) as never, clockOffsetMs: () => null});
      await writer.save('mf-1', {positionMs: 125_000, durationMs: 5_400_000, completed: false}, {final: true});
      for (let i = 0; i < 20; i += 1) await new Promise((resolve) => setTimeout(resolve, 0));
    });
  }

  it('shows the new resume point when the player closes over a movie', async () => {
    let rows: unknown[] = [];
    const detail = {available_on: [], children: 'Movie', media_file_id: 'mf-1', runtime_ms: 5_400_000, work: work({id: 'w1', title: 'Test Movie A'})} as WorkDetail;
    const base = mockDetailFetch({work: detail}).getMockImplementation()!;
    jest.spyOn(global, 'fetch').mockImplementation(async (input: RequestInfo | URL, init?: RequestInit) =>
      String(input instanceof Request ? input.url : input).endsWith('/playback/progress') ? jsonResponse(rows) : (base(input, init) as Promise<Response>),
    );
    const renderer = await renderDetail(fakeNavigation());
    expect(allText(renderer)).not.toContain('2:05');

    rows = [{media_file_id: 'mf-1', work_id: 'w1', position_ms: 125_000, duration_ms: 5_400_000, state: 'part_watched', updated_at: '2026-10-07T12:00:00Z'}];
    await finishPlayback();

    expect(allText(renderer)).toContain('2:05');
  });

  it('asks the server for a new resume plan when the player closes over a series', async () => {
    let plans = 0;
    const detail = {available_on: [], children: {Series: []}, media_file_id: null, runtime_ms: null, work: work({id: 'w1', title: 'Sample Series 1', kind: 'series'})} as unknown as WorkDetail;
    const base = mockDetailFetch({work: detail}).getMockImplementation()!;
    jest.spyOn(global, 'fetch').mockImplementation(async (input: RequestInfo | URL, init?: RequestInit) => {
      if (!String(input instanceof Request ? input.url : input).endsWith('/resume-plan')) return base(input, init) as Promise<Response>;
      plans += 1;
      const target = {kind: 'unfinished', episode_id: 'ep-1', media_file_id: 'mf-1', season_number: 1, episode_number: 1, label: 'S01E01', title: 'Sample Episode 1', position_ms: 0, duration_ms: 1, progress_percent: 0};
      return jsonResponse({series_work_id: 'w1', action: plans === 1 ? 'start' : 'resume', reason: 'x', needs_choice: false, ask_reasons: [], target, options: [target]});
    });
    const renderer = await renderDetail(fakeNavigation());
    await act(async () => {
      for (let i = 0; i < 20; i += 1) await new Promise((resolve) => setTimeout(resolve, 0));
    });
    expect(plans).toBe(1);
    const labels = (): unknown[] => renderer.root.findAll((node) => typeof node.props.accessibilityLabel === 'string').map((node) => node.props.accessibilityLabel);
    const before = labels();
    await finishPlayback();
    expect(plans).toBe(2);
    expect(before).toContain('Start Sample Series 1');
    expect(labels()).toContain('Resume Sample Series 1');
  });
});
