import {buildFallbackRails, followFocus, homeLayout, railWindow} from './HomeScreen';

describe('railWindow', () => {
  it('mounts a few cards past the viewport, never all of a long rail', () => {
    expect(railWindow(12, 0, 0)).toEqual([0, 5]);
    expect(railWindow(12, 352.1 * 4, 6)).toEqual([3, 9]);
    expect(railWindow(3, 0, -1)).toEqual([0, 2]);
  });
  it('always includes the focused card and the next one', () => {
    expect(railWindow(12, 0, 9)).toEqual([0, 10]);
  });
});

describe('railWindow in the cover view', () => {
  it('uses the cover pitch to find the first visible card', () => {
    expect(railWindow(30, 216.2 * 10, 10, 216.2)).toEqual([9, 15]);
  });
});

describe('homeLayout', () => {
  it('matches the web columns for every view and size', () => {
    expect(homeLayout('thumbnail', 'medium').cardW).toBeCloseTo(327.2, 1);
    expect(homeLayout('thumbnail', 'small').cardW).toBeCloseTo(238.9, 1);
    expect(homeLayout('thumbnail', 'large').cardW).toBeCloseTo(503.7, 1);
    expect(homeLayout('cover', 'medium').cardW).toBeCloseTo(191.3, 1);
    expect(homeLayout('cover', 'small').cardW).toBeCloseTo(156.2, 1);
    expect(homeLayout('cover', 'large').cardW).toBeCloseTo(243.9, 1);
    expect(homeLayout('thumbnail', 'medium').railPitch).toBeCloseTo(365.9, 1);
    expect(homeLayout('cover', 'medium').railPitch).toBeCloseTo(468.8, 0);
  });
});

describe('buildFallbackRails', () => {
  it('groups fallback catalog items by kind and omits empty rails', () => {
    const items = [
      {id: 'm1', kind: 'movie', title: 'Test Movie A'},
      {id: 's1', kind: 'series', title: 'Sample Series 1'},
      {id: 'm2', kind: 'movie', title: 'Test Movie B'},
    ] as never;
    const rails = buildFallbackRails(items, {movies: 'Movies', series: 'Series', music: 'Music'});
    expect(rails.map((r) => ({id: r.id, title: r.title, ids: r.items.map((w) => w.id)}))).toEqual([
      {id: 'fallback-movie', title: 'Movies', ids: ['m1', 'm2']},
      {id: 'fallback-series', title: 'Series', ids: ['s1']},
    ]);
  });

  it('returns an empty list when there are no fallback items', () => {
    expect(buildFallbackRails([], {movies: 'Movies', series: 'Series', music: 'Music'})).toEqual([]);
  });
});

describe('followFocus', () => {
  const rail = (id: string, ...works: string[]) => ({id, title: id, items: works.map((work) => ({id: work}) as never)});

  it('stays on the title when On Deck comes back in another order', () => {
    expect(followFocus([rail('primary', 'v', 'w', 'x')], [rail('primary', 'x', 'v', 'w')], {rail: 0, item: 1})).toEqual({rail: 0, item: 2});
  });

  it('follows its rail when another one appears above it', () => {
    expect(followFocus([rail('new', 'a')], [rail('primary', 'x'), rail('new', 'a')], {rail: 0, item: 0})).toEqual({rail: 1, item: 0});
  });

  it('keeps the place when the title is gone', () => {
    const focus = {rail: 0, item: 1};
    expect(followFocus([rail('primary', 'v', 'w')], [rail('primary', 'v', 'x')], focus)).toBe(focus);
  });

  it('moves to the nearest card when its place is gone too', () => {
    // The last title of On Deck was finished and left the rail.
    expect(followFocus([rail('primary', 'v', 'w', 'x')], [rail('primary', 'v', 'w')], {rail: 0, item: 2})).toEqual({rail: 0, item: 1});
    expect(followFocus([rail('new', 'a'), rail('primary', 'x', 'y')], [rail('new', 'a')], {rail: 1, item: 1})).toEqual({rail: 0, item: 0});
    expect(followFocus([], [rail('primary', 'v')], {rail: 0, item: 1})).toEqual({rail: 0, item: 0});
    const focus = {rail: 0, item: 1};
    expect(followFocus([rail('primary', 'v', 'w')], [], focus)).toBe(focus);
  });
});
