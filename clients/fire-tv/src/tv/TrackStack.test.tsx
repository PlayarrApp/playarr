/** Which card takes the focus by itself, and when the viewer's own focus stays. */
import React from 'react';
import {act, create, type ReactTestRenderer} from 'react-test-renderer';
import {Pressable} from 'react-native';
import {ThemeProvider} from '../theme/ThemeProvider';
import {focusNode, getFocusedTag} from '../platform';
import {TrackStack} from './TrackStack';

jest.mock('../platform', () => ({focusNode: jest.fn(), getFocusedTag: jest.fn()}));
(globalThis as unknown as {React: typeof React}).React = React;

const track = {id: 'season-1', title: 'Season 1', meta: '', items: Array.from({length: 20}, (_, i) => ({id: `e${i}`, title: `Episode ${i}`}))};

describe('TrackStack initial focus', () => {
  let renderer: ReactTestRenderer;
  const draw = (next: number | null) => (
    <ThemeProvider>
      <TrackStack tracks={[track]} token={undefined} restY={540} focus={null} onFocus={() => undefined} initial={next === null ? null : {track: 0, item: next}} />
    </ThemeProvider>
  );
  const card = (index: number) => renderer.root.findAllByType(Pressable).find((node) => node.props.accessibilityLabel === `Episode ${index}`);

  beforeEach(() => {
    jest.useFakeTimers();
    jest.clearAllMocks();
    jest.mocked(getFocusedTag).mockReturnValue(7);
  });
  afterEach(() => {
    act(() => renderer.unmount());
    jest.useRealTimers();
  });

  it('focuses "next up" once the plan arrives, although a button has the focus', () => {
    act(() => void (renderer = create(draw(null))));
    expect(focusNode).not.toHaveBeenCalled();
    act(() => renderer.update(draw(2)));
    expect(focusNode).toHaveBeenCalledTimes(1);
  });

  it('leaves the focus alone when "next up" moves, or scrolls out and back in', () => {
    act(() => void (renderer = create(draw(2))));
    expect(focusNode).toHaveBeenCalledTimes(1);
    act(() => renderer.update(draw(3)));
    for (let i = 3; i <= 12; i += 1) act(() => card(i)!.props.onFocus());
    expect(card(3)).toBeUndefined();
    for (let i = 11; i >= 4; i -= 1) act(() => card(i)!.props.onFocus());
    expect(card(3)).toBeDefined();
    expect(focusNode).toHaveBeenCalledTimes(1);
  });

  it('takes the focus again when nothing holds it', () => {
    act(() => void (renderer = create(draw(2))));
    jest.mocked(getFocusedTag).mockReturnValue(undefined);
    act(() => renderer.update(draw(3)));
    expect(focusNode).toHaveBeenCalledTimes(2);
  });
});
