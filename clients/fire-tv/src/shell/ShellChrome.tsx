/**
 * The shell chrome every signed-in screen sits in, drawn at the web TV layout's measurements (1920x1080 CSS px, from the
 * web client's DOM): the logo, the clock, the three-group left rail and the profile chip with the app version.
 */
import React, {useCallback, useEffect, useMemo, useState} from 'react';
import {focusDefaultTarget, focusNode, getFocusedTag, TvFocusScope, useRemoteKey} from '../platform';
import {findNodeHandle, Pressable, StyleSheet, Text, View} from 'react-native';
import type {WorkKind} from '@playarr-tv/api-client';
import {reportFocus} from '../debug/parityControl';
import {lf, lx} from '../debug/layoutMarks';
import {ProfileAvatar} from '../components/ProfileAvatar';
import {localeTagFor, useLanguage, type TranslationKey} from '../i18n/LanguageProvider';
import {mix} from '../theme/color';
import {textRun} from '../theme/fonts';
import {sw} from '../theme/scale';
import {useTheme} from '../theme/ThemeProvider';
import {T, cssClamp, cssRem, cssVh, cssVw} from '../tv/kit';
import {appNow, formatClockDate, formatClockTime, onParityClockChange} from './clock';
import {Icon, type IconName} from './icons';
import {PlayarrLogo} from './Logo';

export type RailTarget = 'downloads' | 'search' | 'home' | 'series' | 'movies' | 'sites' | 'music' | 'playlists' | 'watchlist' | 'requests' | 'calendar';

interface RailItem {
  target: RailTarget;
  labelKey: TranslationKey;
  label: string;
  icon: IconName;
  /** Shown only when the server has this kind of work (the web filters its rail the same way). */
  workKind?: WorkKind;
}

interface RailGroup {
  id: string;
  items: readonly RailItem[];
}

const RAIL_GROUPS: readonly RailGroup[] = [
  {
    id: 'search',
    items: [
      {target: 'downloads', labelKey: 'shell.nav.downloads', label: 'Downloads', icon: 'downloads'},
      {target: 'search', labelKey: 'shell.nav.search', label: 'Search', icon: 'search'},
    ],
  },
  {
    id: 'library',
    items: [
      {target: 'home', labelKey: 'shell.nav.home', label: 'Home', icon: 'home'},
      {target: 'series', labelKey: 'shell.nav.series', label: 'Series', icon: 'series', workKind: 'series'},
      {target: 'movies', labelKey: 'shell.nav.movies', label: 'Movies', icon: 'movies', workKind: 'movie'},
      {target: 'sites', labelKey: 'shell.nav.sites', label: 'Sites', icon: 'sites', workKind: 'site'},
      {target: 'music', labelKey: 'shell.nav.music', label: 'Music', icon: 'music', workKind: 'artist'},
    ],
  },
  {
    id: 'playlists',
    items: [
      {target: 'playlists', labelKey: 'shell.nav.playlists', label: 'Playlists', icon: 'playlists'},
      {target: 'watchlist', labelKey: 'shell.nav.watchlist', label: 'Watchlist', icon: 'watchlist'},
      {target: 'requests', labelKey: 'shell.nav.requests', label: 'Requests', icon: 'requests'},
      {target: 'calendar', labelKey: 'shell.nav.calendar', label: 'Calendar', icon: 'calendar'},
    ],
  },
];

/** Rail order, top to bottom (the capture driver walks it with the D-pad). */
/** The groups a server offers: items for a kind of work it lacks are dropped, and so are groups left empty. */
export function visibleRailGroups(kinds: ReadonlySet<WorkKind> | null): readonly RailGroup[] {
  if (kinds === null) return [];
  return RAIL_GROUPS.map((group) => ({...group, items: group.items.filter((item) => !item.workKind || kinds.has(item.workKind))})).filter(
    (group) => group.items.length > 0
  );
}

export const RAIL_ORDER: readonly RailTarget[] = RAIL_GROUPS.flatMap((group) => group.items.map((item) => item.target));

// The web TV rail's lengths, resolved from global.css (.app-nav, .app-nav-group, .app-nav-link) at the 1920x1080 reference viewport
// through the shared 1/64 px rule in kit.tsx: 64 px links (clamp(44px, 5.926vh, 64px)), group padding 0.36rem / 0.42rem,
// the link gap clamp(0.15rem, 0.889vh, 0.6rem) and the group gap clamp(0.25rem, 1.26vh, 0.85rem).
const ITEM = cssClamp(44, cssVh(5.926), 64);
const GROUP_PAD_X = cssRem(0.36);
const GROUP_PAD_Y = cssRem(0.42);
const GROUP_GAP = cssClamp(cssRem(0.15), cssVh(0.889), cssRem(0.6));
const GROUP_BORDER = 1;
const BETWEEN_GROUPS = cssClamp(cssRem(0.25), cssVh(1.26), cssRem(0.85));
const GROUP_X = 42;
/** .app-nav top: clamp(34px, 5.2vh, 66px) + the page control height (the 50 px back button) + clamp(0.4rem, 1.2vh, 0.9rem). */
const RAIL_TOP = cssClamp(34, cssVh(5.2), 66) + 50 + cssClamp(cssRem(0.4), cssVh(1.2), cssRem(0.9));
/** The profile group sits at the foot of .app-nav (bottom clamp(22px, 3.2vh, 46px)) with the version label under it: font clamp(0.38rem, 0.42vw, 0.5rem) / 1, margin-top 0.35rem. */
const VERSION_HEIGHT = cssClamp(cssRem(0.38), cssVw(0.42), cssRem(0.5));
const PROFILE_TOP = 1080 - cssClamp(22, cssVh(3.2), 46) - VERSION_HEIGHT - cssRem(0.35) - groupHeight(1);

function groupHeight(count: number): number {
  return 2 * GROUP_BORDER + 2 * GROUP_PAD_Y + count * ITEM + (count - 1) * GROUP_GAP;
}

function RailLink({
  item,
  active,
  onSelect,
  onActiveNode,
  onNode,
  up,
  down,
  index,
}: {
  item: RailItem;
  index: number;
  active: boolean;
  onSelect: (target: RailTarget) => void;
  onActiveNode: (node: unknown) => void;
  onNode: (key: string, node: unknown) => void;
  up?: number;
  down?: number;
}): React.ReactElement {
  const {colour} = useTheme();
  const {t} = useLanguage();
  const [focused, setFocused] = useState(false);
  const lit = active || focused;
  const label = t(item.labelKey);
  // A stable callback: an inline ref function is detached and re-attached on every commit, and its setState then
  // re-rendered the rail without end (the JS thread froze and the remote went dead).
  const activeRefCallback = useCallback(
    (node: unknown) => {
      if (node) onNode(item.target, node);
      if (active && node) onActiveNode(node);
    },
    [active, onActiveNode, onNode, item.target],
  );
  const ink = lit ? colour.ink : colour.inkMuted;
  return (
    <Pressable
      ref={activeRefCallback}
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityState={{selected: active}}
      {...lx('link', label)}
      {...({nextFocusUp: up, nextFocusDown: down} as object)}
      onFocus={(event) => {
        reportFocus(item.label, {rail: 'nav', index}, undefined, event.nativeEvent.target);
        setFocused(true);
      }}
      onBlur={() => setFocused(false)}
      onPress={() => onSelect(item.target)}
      style={{
        width: sw(ITEM),
        minHeight: sw(ITEM),
        paddingVertical: sw(4),
        borderRadius: sw(16),
        alignItems: 'center',
        justifyContent: 'center',
        backgroundColor: focused ? mix(colour.ink, 0.14) : active ? mix(colour.ink, 0.09) : 'transparent',
        transform: [{scale: focused ? 1.1 : active ? 1.05 : 1}],
      }}
    >
      <Icon name={item.icon} size={sw(20)} color={ink} />
      <View style={{marginTop: sw(3), maxWidth: sw(ITEM - 4), flexShrink: 1}}>
        <T size={8.832} weight={680} ls={0.309} lh={12.5} color={ink} lines={1}>
          {label}
        </T>
      </View>
    </Pressable>
  );
}

function Rail({
  active,
  onSelect,
  groups,
  children,
}: {
  active: RailTarget | null;
  onSelect: (target: RailTarget) => void;
  groups: readonly RailGroup[];
  /** The profile group: inside the rail's focus scope, so LEFT from low content still lands on the page's own item. */
  children?: React.ReactNode;
}): React.ReactElement {
  const {colour} = useTheme();
  let y = RAIL_TOP;
  // Entering the rail from the content (LEFT) lands on the page's own item, and UP/DOWN stay inside it, like the web.
  // Held in state, not a ref: the focus guide reads its destination at render, and a ref is still empty on the first render,
  // so LEFT from the content found no rail item until something else re-rendered the rail.
  const [activeNode, setActiveNode] = useState<unknown>(null);
  const activeRef = useMemo(() => ({current: activeNode}), [activeNode]);
  // UP and DOWN step to the neighbouring item through every group, as the web does: the native engine otherwise picks the
  // nearest view below, which from the end of a group is a card in the content, not the next group's first item.
  const [tags, setTags] = useState<Record<string, number>>({});
  const onNode = useCallback((key: string, node: unknown) => {
    const tag = findNodeHandle(node as never);
    if (tag !== null) setTags((previous) => (previous[key] === tag ? previous : {...previous, [key]: tag}));
  }, []);
  const order = groups.flatMap((group) => group.items.map((item) => item.target as string));
  // Vega drops focus when the focused view unmounts (a list re-rendered by late data), and then the D-pad does nothing.
  // The web never loses focus, so a direction key with nothing focused lands on the page default or the rail's item.
  useRemoteKey((key, raw) => {
    if (raw.eventKeyAction !== 0 || !['up', 'down', 'left', 'right'].includes(key)) return;
    // The page's own default first (web data-tv-focus-default), else the rail's item.
    if (!getFocusedTag() && !focusDefaultTarget()) focusNode(activeRef);
  });
  return (
    <TvFocusScope trap={['up', 'down']} style={{position: 'absolute', left: 0, top: 0, width: sw(128), height: sw(1080)}}>
      {groups.map((group) => {
        const height = groupHeight(group.items.length);
        const groupTop = y;
        y += height + BETWEEN_GROUPS;
        return (
          <View
            key={group.id}
            style={{
              position: 'absolute',
              left: sw(GROUP_X),
              top: sw(groupTop),
              width: sw(2 * GROUP_BORDER + 2 * GROUP_PAD_X + ITEM),
              height: sw(height),
              borderRadius: sw(22),
              borderWidth: GROUP_BORDER,
              borderColor: mix(colour.line, 0.48),
              backgroundColor: mix(colour.surfaceStrong, 0.56),
              paddingHorizontal: sw(GROUP_PAD_X),
              paddingVertical: sw(GROUP_PAD_Y),
            }}
          >
            {group.items.map((item, index) => (
              <View key={item.target} style={{marginTop: index === 0 ? 0 : sw(GROUP_GAP)}}>
                <RailLink
                  item={item}
                  index={order.indexOf(item.target)}
                  active={active === item.target}
                  onSelect={onSelect}
                  onActiveNode={setActiveNode}
                  onNode={onNode}
                  up={tags[order[order.indexOf(item.target) - 1] ?? '']}
                  down={tags[order[order.indexOf(item.target) + 1] ?? ''] ?? tags.profile}
                />
              </View>
            ))}
          </View>
        );
      })}
      {React.isValidElement(children)
        ? React.cloneElement(children as React.ReactElement<Partial<ProfileChipProps>>, {onNode, up: tags[order[order.length - 1] ?? ''], navCount: order.length})
        : children}
    </TvFocusScope>
  );
}

/** The clock; `x` is its right edge in CSS px (the web right-aligns it to a fixed column). */
export function ShellClock({right}: {right: number}): React.ReactElement {
  const {colour} = useTheme();
  const {language} = useLanguage();
  const [now, setNow] = useState(appNow);
  useEffect(() => {
    const timer = setInterval(() => setNow(appNow()), 15000);
    const unsubscribe = onParityClockChange(() => setNow(appNow()));
    return () => {
      clearInterval(timer);
      unsubscribe();
    };
  }, []);
  const locale = localeTagFor(language);
  return (
    <View style={{position: 'absolute', top: sw(60.2), right: sw(1920 - right), height: sw(42), flexDirection: 'row', alignItems: 'center'}}>
      <Text {...lf()} style={[textRun(17.28, 760, {letterSpacing: -0.5184}), {color: colour.ink, fontSize: sw(17.28)}]}>{formatClockTime(now)}</Text>
      <Text
        {...lf()}
        style={[
          textRun(11.136, 640, {letterSpacing: 0.4454, lineHeight: sw(15.5)}),
          {color: colour.ink, marginLeft: sw(11.2), textTransform: 'uppercase', fontSize: sw(11.136)},
        ]}
      >
        {formatClockDate(now, undefined, locale)}
      </Text>
    </View>
  );
}

export interface ProfileChipProps {
  profileId: string | undefined;
  name: string;
  version: string;
  onPress: () => void;
  /** Set by the rail: registers this node and names the item above it. */
  onNode?: (key: string, node: unknown) => void;
  up?: number;
  /** The number of items above the profile entry: its index in the rail. */
  navCount?: number;
}

function ProfileChip({profileId, name, version, onPress, onNode, up, navCount = 0}: ProfileChipProps): React.ReactElement {
  const {colour} = useTheme();
  const [focused, setFocused] = useState(false);
  const ink = focused ? colour.ink : colour.inkMuted;
  // The web's rail profile group: one rail link holding the 20 px avatar and the first word of the name (shortProfileName).
  const shortName = name.trim().split(/\s+/)[0] || name;
  return (
    <>
      <View
        style={{
          position: 'absolute',
          left: sw(GROUP_X),
          top: sw(PROFILE_TOP),
          width: sw(2 * GROUP_BORDER + 2 * GROUP_PAD_X + ITEM),
          height: sw(groupHeight(1)),
          borderRadius: sw(22),
          borderWidth: GROUP_BORDER,
          borderColor: mix(colour.line, 0.48),
          backgroundColor: mix(colour.surfaceStrong, 0.56),
          paddingHorizontal: sw(GROUP_PAD_X),
          paddingVertical: sw(GROUP_PAD_Y),
        }}
      >
        <Pressable
          ref={(node) => {
            if (node) onNode?.('profile', node);
          }}
          {...({nextFocusUp: up} as object)}
          accessibilityRole="button"
          accessibilityLabel={`Profile ${name}`}
          {...lx('link', `Signed in as ${name}. Open profiles.`)}
          onFocus={(event) => {
            reportFocus('device', {rail: 'nav', index: navCount}, undefined, event.nativeEvent.target);
            setFocused(true);
          }}
          onBlur={() => setFocused(false)}
          onPress={onPress}
          style={{
            width: sw(ITEM),
            height: sw(ITEM),
            borderRadius: sw(16),
            alignItems: 'center',
            justifyContent: 'center',
            backgroundColor: focused ? mix(colour.ink, 0.14) : 'transparent',
            transform: [{scale: focused ? 1.1 : 1}],
          }}
        >
          <View {...lx('container', '', 50)} style={{width: sw(20), height: sw(20)}}>
            {profileId ? <ProfileAvatar profileId={profileId} size={sw(20)} /> : null}
          </View>
          <View style={{marginTop: sw(3), maxWidth: sw(58), flexShrink: 1}}>
            <T size={8.832} weight={680} ls={0.309} lh={12.5} color={ink} lines={1}>
              {shortName}
            </T>
          </View>
        </Pressable>
      </View>
      <Text
        {...lf()}
        style={[
          textRun(8, 700, {letterSpacing: 0.32, mono: true}),
          {position: 'absolute', left: sw(GROUP_X), width: sw(78), textAlign: 'center', top: sw(1036.5), color: colour.ink, fontSize: sw(8)},
        ]}
      >
        {`v${version}`}
      </Text>
    </>
  );
}

export interface ShellChromeProps {
  active: RailTarget | null;
  profileId: string | undefined;
  profileName: string;
  version: string;
  onSelect: (target: RailTarget) => void;
  onOpenProfiles: () => void;
  /** Hide the clock when the page draws its own header (the library and detail pages place it themselves). */
  clockRight?: number | null;
  /** The kinds of work the server has; null until known (the rail is not drawn until then, like the web). */
  availableWorkKinds: ReadonlySet<WorkKind> | null;
}

export function ShellChrome(props: ShellChromeProps): React.ReactElement {
  const {active, profileId, profileName, version, onSelect, onOpenProfiles, clockRight = 633.6, availableWorkKinds} = props;
  return (
    <View pointerEvents="box-none" nativeID="parity-shell" style={StyleSheet.absoluteFill}>
      <View style={{position: 'absolute', left: sw(60.6), top: sw(60.2), width: sw(42), height: sw(42)}}>
        <PlayarrLogo size={sw(42)} />
      </View>
      {clockRight === null ? null : <ShellClock right={clockRight} />}
      <Rail active={active} onSelect={onSelect} groups={visibleRailGroups(availableWorkKinds)}>
        <ProfileChip profileId={profileId} name={profileName} version={version} onPress={onOpenProfiles} />
      </Rail>
    </View>
  );
}
