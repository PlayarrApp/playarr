/**
 * The vertical stack of tracks on the right of a detail-style page (the web's `tv-rail-surface.is-vertical-tracks`): each
 * track is a heading, a count and a row of cards. The focused track sits at FOCUS_Y; each track scrolls through its own
 * left offset, so the focus engine measures real frames and UP and DOWN stay geometric.
 */
import React, {useEffect, useRef, useState} from 'react';
import {Animated, Easing, Pressable, View} from 'react-native';
import LinearGradient from '@amazon-devices/react-linear-gradient';
import type {WatchProgress} from '@playarr-tv/api-client';
import {ArtworkImage} from '../components/ArtworkImage';
import {focusNode, getFocusedTag} from '../platform';
import {useTheme} from '../theme/ThemeProvider';
import {EdgeFade, TRACK_GUTTER} from './EdgeFade';
import {Box, T, u} from './kit';
import {CardCaption, MediaFocus} from './mediaFocus';
import {WatchState} from './WatchState';
import {reportFocus} from '../debug/parityControl';
import {lx} from '../debug/layoutMarks';

const TRACK_X = 881.6;
const TRACK_VIEW_X = 729.6;
const TRACK_VIEW_W = 1920 - TRACK_VIEW_X;
const CARD_W = 268;
const CARD_H = 150.8;
const CARD_PITCH = 293;
// Similar Titles uses the library's title card (web .tv-title-card-art): 327.2 x 184, 352.1 px apart, 12.48 px corners.
const TITLE_W = 327.2;
const TITLE_H = 184;
const TITLE_PITCH = 352.1;
const TRACK_PITCH = 314.8;
// Measured on the web film page: Chapters to Cast is 351 px, and each cast or crew track is 284.2 px tall.
const CHAPTERS_PITCH = 351;
const PERSON_TRACK_PITCH = 284.2;
/** The distance from a track's heading to the next track's heading. */
// Web .tv-media-track spacing: the seasons of one show sit close (--tv-track-gap-related), every other track follows a section gap.
const SECTION_EXTRA = CHAPTERS_PITCH - TRACK_PITCH;
export function trackPitch(track: Pick<Track, 'id' | 'items'>, next?: Pick<Track, 'id' | 'items'>): number {
  if (isPersonTrack(track as Track)) return PERSON_TRACK_PITCH;
  if (track.id === 'chapters') return CHAPTERS_PITCH;
  return next && !(track.id.startsWith('season-') && next.id.startsWith('season-')) ? TRACK_PITCH + SECTION_EXTRA : TRACK_PITCH;
}
/** Where track `index` starts, below `restY`. */
export function trackY(tracks: readonly Pick<Track, 'id' | 'items'>[], restY: number, index: number): number {
  let y = restY;
  for (let i = 0; i < index; i += 1) y += trackPitch(tracks[i]!, tracks[i + 1]);
  return y;
}
// Cast and crew (web .tv-person-card at 1920): a 103.7 px circle centred in a 152 px cell, cells 176.9 px apart.
const PERSON_CELL = 152;
const PERSON_SIZE = 103.7;
const PERSON_PITCH = 176.9;
const isPersonTrack = (track: Track): boolean => track.items[0]?.person === true;
/** Where the focused track's heading sits. */
// Web: the focused track's heading sits at 358 px (series page, Season 1 with an episode focused).
const FOCUS_Y = 358;
/** A track's height from its heading to the bottom of its captions: it is visible without scrolling when it ends inside the screen. */
const TRACK_FIT_H = 270;

export interface TrackItem {
  id: string;
  /** Artwork address, if any. */
  art?: string;
  /** Text drawn on the artwork's corner (the episode or chapter number). */
  badge?: string;
  /** The first caption run (muted, small): the episode code, a time or a kind. */
  small?: string;
  title: string;
  /** People tracks put the role under the name instead of before it. */
  stacked?: boolean;
  /** The web link's accessible name (parity layout export). */
  web?: string;
  /** A title of the library (Similar Titles): drawn as the library's wide title card. */
  wide?: boolean;
  /** A cast or crew headshot: drawn as web's circular person card. */
  person?: boolean;
  initials?: string;
  progress?: WatchProgress;
  unseenDot?: boolean;
  onPress?: () => void;
  onFocus?: () => void;
}

export interface Track {
  id: string;
  title: string;
  meta: string;
  items: TrackItem[];
}

export interface TrackStackProps {
  tracks: Track[];
  token: string | undefined;
  restY: number;
  focus: {track: number; item: number} | null;
  onFocus: (focus: {track: number; item: number}) => void;
  initial: {track: number; item: number} | null;
}

export function TrackStack(props: TrackStackProps): React.ReactElement {
  const {colour} = useTheme();
  const {tracks, restY, focus} = props;
  // Vertical position of the stack: the focused track's heading sits at FOCUS_Y; with no focus in the stack it rests.
  // Like the web's scroller, the stack only moves when the focused track would otherwise be below the screen.
  const focusY = focus ? trackY(tracks, restY, focus.track) : 0;
  const shiftTarget = focus && focusY + TRACK_FIT_H > 1080 ? FOCUS_Y - focusY : 0;
  const shift = useRef(new Animated.Value(shiftTarget)).current;
  useEffect(() => {
    const animation = Animated.timing(shift, {toValue: shiftTarget, duration: 220, easing: Easing.out(Easing.cubic), useNativeDriver: false});
    animation.start();
    return () => animation.stop();
  }, [shiftTarget, shift]);

  // The page places the focus on the initial card once. After that the viewer's own focus stays, also when a plan read
  // again after playback moves "next up", or when the initial card scrolls out and is mounted again.
  const placed = useRef(false);

  // Each track scrolls through its own left offset, so the focus engine sees real frames (UP and DOWN stay geometric).
  const scrolls = useRef<Record<string, Animated.Value>>({});
  useEffect(() => () => {
    for (const value of Object.values(scrolls.current)) value.stopAnimation();
  }, []);
  const scrollTargets = useRef<Record<string, number>>({});
  const [offsets, setOffsets] = useState<Record<string, number>>({});
  const leftValue = (id: string): Animated.Value => {
    if (!scrolls.current[id]) scrolls.current[id] = new Animated.Value(u(TRACK_X - TRACK_VIEW_X));
    return scrolls.current[id]!;
  };
  const focusItem = (trackIndex: number, itemIndex: number): void => {
    const track = tracks[trackIndex];
    if (!track) return;
    reportFocus(`open ${track.items[itemIndex]?.title ?? ''}`, {rail: trackIndex, index: itemIndex});
    props.onFocus({track: trackIndex, item: itemIndex});
    const visible = 1920 - TRACK_X;
    const person = isPersonTrack(track);
    const wide = track.items[0]?.wide === true;
    const left = itemIndex * (person ? PERSON_PITCH : wide ? TITLE_PITCH : CARD_PITCH);
    const width = person ? PERSON_CELL : wide ? TITLE_W : CARD_W;
    let target = scrollTargets.current[track.id] ?? 0;
    if (left + width + 46 > target + visible) target = left + width + 46 - visible;
    if (left < target + 8) target = Math.max(0, left - 8);
    scrollTargets.current[track.id] = target;
    setOffsets((current) => ({...current, [track.id]: target}));
    Animated.timing(leftValue(track.id), {toValue: u(TRACK_X - TRACK_VIEW_X) - u(target), duration: 220, easing: Easing.out(Easing.cubic), useNativeDriver: false}).start();
  };

  return (
      <Box x={TRACK_VIEW_X} y={0} w={TRACK_VIEW_W} h={1080} style={{overflow: 'hidden'}} pointerEvents="box-none">
        <Animated.View style={{position: 'absolute', left: 0, top: shift, width: u(TRACK_VIEW_W), height: u(1080)}} pointerEvents="box-none">
          {tracks.map((track, trackIndex) => {
            const y = trackY(tracks, restY, trackIndex);
            const offset = offsets[track.id] ?? 0;
            const pitch = isPersonTrack(track) ? PERSON_PITCH : track.items[0]?.wide === true ? TITLE_PITCH : CARD_PITCH;
            const first = Math.max(0, Math.floor(offset / pitch) - 1);
            const last = Math.min(track.items.length, Math.ceil((offset + 1038) / pitch) + 1);
            const active = focus?.track === trackIndex;
            return (
              <View key={track.id} pointerEvents="box-none">
                <View style={{position: 'absolute', left: u(TRACK_X - TRACK_VIEW_X), top: u(y)}}>
                  <T heading size={17.664} weight={610} ls={-0.53} lh={26.5} color={colour.ink}>
                    {track.title}
                  </T>
                  <View style={{marginTop: u(4)}}>
                    <T size={9.984} weight={400} color={colour.inkMuted}>
                      {track.meta}
                    </T>
                  </View>
                </View>
                <Animated.View style={{position: 'absolute', left: leftValue(track.id), top: u(y + 80.7), flexDirection: 'row'}} pointerEvents="box-none">
                  {track.items.slice(first, last).map((item, relative) => {
                    const itemIndex = first + relative;
                    return (
                      <TrackCard
                        key={item.id}
                        item={item}
                        x={itemIndex * pitch}
                        token={props.token}
                        selected={active && focus?.item === itemIndex}
                        placed={placed}
                        preferred={props.initial?.track === trackIndex && props.initial.item === itemIndex}
                        onFocus={() => {
                          focusItem(trackIndex, itemIndex);
                          item.onFocus?.();
                        }}
                      />
                    );
                  })}
                </Animated.View>
                <EdgeFade kind="gutter" tint side="left" active={offset > 0} x={0} y={y + 60} w={TRACK_VIEW_W} h={230} size={TRACK_GUTTER} />
                <EdgeFade side="right" active={track.items.length * pitch - offset > 1920 - TRACK_X + 8} x={0} y={y + 60} w={TRACK_VIEW_W} h={230} />
              </View>
            );
          })}
        </Animated.View>
        {/* The web's page scroller fades its end edge while more tracks continue below. */}
        <EdgeFade side="bottom" active={tracks.length > 0 && trackY(tracks, restY, tracks.length - 1) + shiftTarget + TRACK_FIT_H > 1080} x={0} y={0} w={TRACK_VIEW_W} h={1080} />
      </Box>
  );
}

function TrackCard({item, x, token, selected, placed, preferred, onFocus}: {item: TrackItem; x: number; token: string | undefined; selected: boolean; placed: React.MutableRefObject<boolean>; preferred: boolean; onFocus: () => void}): React.ReactElement {
  const {colour} = useTheme();
  // hasTVPreferredFocus only wins while nothing else holds focus; the detail page mounts its buttons first, so the
  // next-up episode takes focus explicitly once it exists (owner rule: a series page opens on the next item to play).
  const ref = useRef<View>(null);
  useEffect(() => {
    if (!preferred || (placed.current && getFocusedTag())) return;
    placed.current = true;
    focusNode(ref);
  }, [placed, preferred]);
  if (item.person) {
    return (
      <Pressable
        ref={ref}
        accessibilityRole="button"
        accessibilityLabel={item.title}
        hasTVPreferredFocus={preferred}
        onFocus={onFocus}
        onPress={item.onPress}
        style={{position: 'absolute', left: u(x), top: 0, width: u(PERSON_CELL), alignItems: 'center'}}
      >
        <MediaFocus focused={selected} width={PERSON_SIZE} height={PERSON_SIZE} radius={PERSON_SIZE / 2}>
          <View style={{width: '100%', height: '100%', borderRadius: u(PERSON_SIZE / 2), overflow: 'hidden', backgroundColor: colour.surfaceSoft, alignItems: 'center', justifyContent: 'center'}}>
            {item.art ? (
              <ArtworkImage uri={item.art} accessToken={token} style={{position: 'absolute', left: 0, top: 0, width: '100%', height: '100%'}} resizeMode="cover" />
            ) : item.initials ? (
              <T size={26} weight={640} color={colour.inkSoft}>
                {item.initials}
              </T>
            ) : null}
          </View>
        </MediaFocus>
        <View style={{marginTop: u(11.4), width: u(PERSON_CELL), alignItems: 'center'}}>
          <T size={11.52} weight={610} ls={-0.1728} lh={17.3} color={colour.ink} lines={2} style={{textAlign: 'center'}}>
            {item.title}
          </T>
          {item.small ? (
            <View style={{marginTop: u(3.8)}}>
              <T size={8.832} weight={700} lh={13.2} color={colour.inkMuted} lines={2} style={{textAlign: 'center'}}>
                {item.small}
              </T>
            </View>
          ) : null}
        </View>
      </Pressable>
    );
  }
  return (
    <Pressable
      ref={ref}
      accessibilityRole="button"
      accessibilityLabel={item.title}
      {...(item.web ? lx('link', item.web) : null)}
      hasTVPreferredFocus={preferred}
      onFocus={onFocus}
      onPress={item.onPress}
      style={{position: 'absolute', left: u(x), top: 0, width: u(item.wide ? TITLE_W : CARD_W)}}
    >
      <MediaFocus focused={selected} width={item.wide ? TITLE_W : CARD_W} height={item.wide ? TITLE_H : CARD_H} radius={item.wide ? 12.48 : 13.44}>
        <View style={{width: '100%', height: '100%', backgroundColor: colour.surfaceSoft, alignItems: 'center', justifyContent: 'center'}}>
          {item.art ? (
            <ArtworkImage uri={item.art} accessToken={token} style={{position: 'absolute', left: 0, top: 0, width: '100%', height: '100%'}} resizeMode="cover" focalY={item.person ? 0.2 : undefined} />
          ) : item.initials ? (
            <T size={28} weight={600} color={colour.inkMuted}>
              {item.initials}
            </T>
          ) : null}
        </View>
        {item.badge ? (
          <>
            {/* web .tv-episode-art::after: linear-gradient(135deg, rgba(0,0,0,.05), rgba(0,0,0,.48)); the 135deg line of a 268 x 150.8 box runs from (0.109, -0.194) to (0.891, 1.194). */}
            <LinearGradient
              pointerEvents="none"
              style={{position: 'absolute', left: 0, right: 0, top: 0, bottom: 0}}
              start={{x: 0.109, y: -0.194}}
              end={{x: 0.891, y: 1.194}}
              colors={['rgba(0,0,0,0.05)', 'rgba(0,0,0,0.48)']}
            />
            <View style={{position: 'absolute', right: u(11.6), bottom: u(8.9)}}>
              <T size={19.2} weight={560} lh={28.8} color="#ffffff">
                {item.badge}
              </T>
            </View>
          </>
        ) : null}
        <WatchState progress={item.progress} showUnwatched={item.unseenDot === true} dot={13} inset={10.5} />
      </MediaFocus>
      <View style={{marginTop: u(11.4)}}>
        <CardCaption focused={selected} artH={item.wide ? TITLE_H : CARD_H} gap={11.4}>
        {item.stacked ? (
          <>
            <T size={11.52} weight={610} ls={-0.1728} lh={17.3} color={colour.ink} lines={1}>
              {item.title}
            </T>
            {item.small ? (
              <View style={{marginTop: u(3.8)}}>
                <T size={8.832} weight={700} lh={13.2} color={colour.inkMuted} lines={1}>
                  {item.small}
                </T>
              </View>
            ) : null}
          </>
        ) : (
          <View style={{flexDirection: 'row', alignItems: 'center', width: u(item.wide ? TITLE_W : CARD_W)}}>
            {item.small ? (
              <View style={{marginRight: u(8)}}>
                <T size={8.832} weight={700} lh={13.2} color={colour.inkMuted}>
                  {item.small}
                </T>
              </View>
            ) : null}
            <View style={{flex: 1}}>
              <T size={11.52} weight={610} ls={-0.1728} lh={17.3} color={colour.ink} lines={1}>
                {item.title}
              </T>
            </View>
          </View>
        )}
      </CardCaption>
      </View>
    </Pressable>
  );
}
