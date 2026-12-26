/** Home's stacked-card chooser: the picked option is recorded and played, and Back closes the chooser before it leaves Home. */
import React from 'react';
import {act, create, type ReactTestRenderer} from 'react-test-renderer';
import {ApiClientProvider} from '../api/ApiClientProvider';
import {LanguageProvider} from '../i18n/LanguageProvider';
import {ROUTES} from '../navigation/routes';
import {HomeScreen} from './HomeScreen';

(globalThis as unknown as {React: typeof React}).React = React;

const mockNavigation = {navigate: jest.fn(), goBack: jest.fn(), canGoBack: () => true, addListener: () => () => undefined};
const mockBack: {handler?: () => boolean | void} = {};

jest.mock('../platform/focus', () => ({TvFocusScope: ({children}: {children: unknown}) => children, focusNode: jest.fn(), useDefaultFocus: jest.fn(), focusDefaultTarget: jest.fn(), getFocusedTag: jest.fn()}));
jest.mock('../platform/lifecycle', () => ({
  useBackHandler: (handler: () => boolean | void) => {
    mockBack.handler = handler;
  },
  useAppForeground: () => true,
}));
jest.mock('../platform/remote', () => ({useRemoteKey: jest.fn()}));
jest.mock('../navigation/useOnTop', () => ({useOnTop: () => true}));
jest.mock('@amazon-devices/react-navigation__native', () => ({useNavigation: () => mockNavigation, useRoute: () => ({name: 'Home', params: undefined})}));

const series = {
  id: 's1', title: 'Sample Series 1', sort_title: 'Sample Series 1', kind: 'series', added_at: '2026-01-01T00:00:00Z',
  availability: 'available', external_refs: [], genres: [], images: [], monitored: true, overview: null, tags: [],
};
const option = (kind: string, n: number): object => ({
  kind, episode_id: `ep-${n}`, media_file_id: `mf-${n}`, season_number: 1, episode_number: n, label: `S01E0${n}`, title: `Episode ${n}`, progress_percent: 0,
});
const plan = {series_work_id: 's1', action: 'resume', needs_choice: true, target: option('unfinished', 1), options: [option('unfinished', 1), option('missed_episode', 2)]};
const detail = {
  work: series, available_on: [], media_file_id: null, runtime_ms: null,
  children: {Series: [{
    season: {id: 'season-1', series_work_id: 's1', season_number: 1, title: null, overview: null, monitored: true, availability: 'available'},
    episodes: [1, 2].map((n) => ({
      episode: {id: `ep-${n}`, season_id: 'season-1', episode_number: n, title: `Episode ${n}`, overview: null, images: [], monitored: true, availability: 'available'},
      media_file_id: `mf-${n}`, runtime_ms: 1000,
    })),
  }]},
};

let choice: {status: number; body?: unknown};
let posted: unknown[];
let renderer: ReactTestRenderer;
const onPlay = jest.fn();

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {status, headers: {'Content-Type': 'application/json'}});
}

async function settle(): Promise<void> {
  await act(async () => {
    await new Promise((resolve) => setTimeout(resolve, 20));
  });
}

function buttons(label: string): Array<{props: {onPress: () => void}}> {
  return renderer.root.findAll((node) => node.props.accessibilityLabel === label && typeof node.props.onPress === 'function', {deep: false}) as never;
}

async function press(label: string): Promise<void> {
  await act(async () => {
    buttons(label)[0]!.props.onPress();
  });
}

/** The On deck card; its label is the title and subtitle in a debug build. */
const CARD = 'Sample Series 1 Sample Series 1 · S01 E01';
const OPTION = 'S01E02 · Episode 2';

describe('Home resume chooser', () => {
  beforeEach(async () => {
    jest.clearAllMocks();
    posted = [];
    choice = {status: 200, body: {...plan, needs_choice: false}};
    jest.spyOn(global, 'fetch').mockImplementation(async (input: unknown, init?: RequestInit) => {
      const request = input instanceof Request ? input : new Request(String(input), init);
      const path = new URL(request.url).pathname;
      if (path.endsWith('/resume-plan/choice')) {
        posted.push(await request.json());
        return json(choice.body ?? {error: 'bad_request', message: 'not offered'}, choice.status);
      }
      if (path.endsWith('/resume-plans')) return json([plan]);
      if (path.endsWith('/home/rails')) return json({rails: [{id: 'r1', title: 'Recently added', items: [series]}]});
      if (path.endsWith('/catalog')) return json({items: [], total: 0});
      if (path.endsWith('/catalog/s1')) return json(detail);
      return json([]);
    });
    await act(async () => {
      renderer = create(
        <ApiClientProvider>
          <LanguageProvider>
            <HomeScreen onPlay={onPlay} />
          </LanguageProvider>
        </ApiClientProvider>,
      );
    });
    await settle();
    await press(CARD);
    expect(buttons(OPTION)).toHaveLength(1);
  });

  afterEach(() => {
    act(() => renderer.unmount());
    jest.restoreAllMocks();
  });

  it('records the picked option, plays it and stops asking', async () => {
    await press(OPTION);
    await settle();

    expect(posted).toEqual([{kind: 'missed_episode', episode_id: 'ep-2'}]);
    expect(onPlay).toHaveBeenCalledWith('mf-2', {title: 'Sample Series 1 · Episode 2'});
    expect(mockNavigation.navigate).not.toHaveBeenCalled();
    expect(buttons(OPTION)).toHaveLength(0);

    // The recorded answer settles the plan, so the card is no longer stacked and opens the series.
    await press(CARD);
    expect(buttons(OPTION)).toHaveLength(0);
    expect(mockNavigation.navigate).toHaveBeenCalledWith(ROUTES.workDetail, {workId: 's1', backTo: ROUTES.home});
  });

  it('still plays when the answer cannot be recorded', async () => {
    choice = {status: 400};
    await press(OPTION);
    await settle();

    expect(onPlay).toHaveBeenCalledWith('mf-2', {title: 'Sample Series 1 · Episode 2'});
  });

  it('closes on Back without leaving Home', async () => {
    let handled: boolean | void = false;
    await act(async () => {
      handled = mockBack.handler?.();
    });

    expect(handled).toBe(true);
    expect(buttons(OPTION)).toHaveLength(0);
    expect(mockNavigation.goBack).not.toHaveBeenCalled();
    expect(mockNavigation.navigate).not.toHaveBeenCalled();
  });
});
