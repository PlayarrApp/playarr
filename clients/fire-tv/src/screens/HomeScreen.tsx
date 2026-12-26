/**
 * Home, drawn at the web TV layout's measurements (`clients/tv-web/web/src/pages/Home.tsx`): the stage with the focused
 * title's key art, the title panel on the left, and the vertical stack of rails on the right
 * (the merged "Start watching" rail first, then the server's rails, then the sites rails).
 */
import React, {memo, useCallback, useEffect, useMemo, useRef, useState} from 'react';
import {readArtworkSize, type ArtworkSize} from '../lib/libraryView';
import {readHomeView} from './settings/panels';
import {Animated, Easing, findNodeHandle, Pressable, View} from 'react-native';
import {useNavigation, type NavigationProp, type ParamListBase} from '@amazon-devices/react-navigation__native';
import type {ResumePlan, WatchProgress, Work} from '@playarr-tv/api-client';
import {useCatalogBrowse, useHomeRails, useWorkDetail} from '@playarr-tv/api-client/react';
import {useApiClient} from '../api/ApiClientProvider';
import {mediaThumbnailUrl, preferredArtworkKind, workArtworkUrl} from '../api/artworkUrl';
import {ArtworkImage} from '../components/ArtworkImage';
import {useLanguage} from '../i18n/LanguageProvider';
import {useBackLayer, useTvBackNavigation} from '../navigation/backPolicy';
import {onProgressSaved} from '../lib/progressWriter';
import {useOnTop} from '../navigation/useOnTop';
import {ROUTES} from '../navigation/routes';
import {useTheme} from '../theme/ThemeProvider';
import {focusNode, getFocusedTag, useDefaultFocus, useRemoteKey} from '../platform';
import {TvFocusScope} from '../platform/focus';
import {loadOnDeck, type OnDeckEntry} from '../lib/onDeck';
import {isStackedPlan} from '../lib/resumePlan';
import {runtimeLabel} from '../lib/runtimeLabel';
import {blend} from '../theme/color';
import {EdgeFade} from '../tv/EdgeFade';
import {CardCaption, focusInk, MediaFocus} from '../tv/mediaFocus';
import {lx, NATIVE_DRIVER} from '../debug/layoutMarks';
import {BalancedT, Box, CARD_GRID_GAP, CARD_GRID_GAP_COVER, CARD_PAD_LEFT, cardWidth, cssClamp, cssVh, HERO_COPY_GAP, HERO_PROVIDER_GAP, HERO_TOP, PAGE_START, RAIL_LEFT, RAIL_WIDTH, T, u} from '../tv/kit';
import {indexWatchProgressByWork, WatchState} from '../tv/WatchState';
import {RailFrost, Stage} from '../tv/Stage';
import {ActionsDrawer} from '../tv/ActionsDrawer';
import {PlaylistSheet} from '../tv/PlaylistSheet';
import {useAccessToken} from './LibraryScreen';
import type {PlayOptions} from './WorkDetailScreen';
import {reportFocus} from '../debug/parityControl';

interface HomeRail {
  id: string;
  title: string;
  items: Work[];
}

/**
 * Home card metrics at 1920x1080, measured on the web: thumbnail view is 327.2 px wide 16:9 art on a 352.1 px pitch with rails
 * 365.9 px apart; cover view (Settings > Appearance > Home screen artwork) is 191.3 px wide 2:3 art on a 216.2 px pitch with rails
 * 468.7 px apart, and the focused rail's heading is held 51 px higher.
 */
export interface HomeLayout {
  railPitch: number;
  /** Where Home opens: the first heading sits at the Library grid's first-row top (web `--library-rail-top`). */
  firstHeadingY: number;
  /** Where a later rail's heading is held once focus reaches it (web centres the rail; the first rail cannot centre above the top). */
  centredHeadingY: number;
  cardPitch: number;
  cardW: number;
  artH: number;
  /** Art + gap 11.25 + title 17.9 + gap 2.5 + subtitle 11.5. */
  cardH: number;
  cover: boolean;
}
/** Web's `--card-w` / `--card-w-cover`: the 62 vw rail less its padding, split into 3 (thumbnail) or 5 (cover) columns, one more when small and one fewer when large. */
const COLUMNS: Record<'thumbnail' | 'cover', Record<ArtworkSize, number>> = {thumbnail: {small: 4, medium: 3, large: 2}, cover: {small: 6, medium: 5, large: 4}};
const GRID_GAP = {thumbnail: CARD_GRID_GAP, cover: CARD_GRID_GAP_COVER};
/** Web `--library-rail-top`: clamp(128px, 15 * viewport-unit, 174px) = 162 px at 1920 x 1080. */
const LIBRARY_RAIL_TOP = cssClamp(128, cssVh(15), 174);
/** Web `--card-pad-left` (`--library-rail-left`): the Library grid's left padding, which Home's rails now start at and fade over. */
const RAIL_GUTTER = CARD_PAD_LEFT;
const HOME_CARD_GAP = 24.96;
const COPY_H = 43.15;
export function homeLayout(view: 'thumbnail' | 'cover', size: ArtworkSize): HomeLayout {
  const cols = COLUMNS[view][size];
  const cardW = cardWidth(cols, GRID_GAP[view]);
  const artH = view === 'cover' ? cardW * 1.5 : (cardW * 9) / 16;
  const cardH = artH + COPY_H;
  // The stack keeps its centre: a taller card moves the first heading up by half the extra height.
  return {railPitch: cardH + 138.7, firstHeadingY: LIBRARY_RAIL_TOP, centredHeadingY: 402 - (cardH - 227.2) / 2, cardPitch: cardW + HOME_CARD_GAP, cardW, artH, cardH, cover: view === 'cover'};
}
/**
 * The web snaps each card to a whole pixel from its fractional position (x = 783.36 + n * pitch). The device rounds every view's
 * offset from its parent separately, so a card sits at the (rounded) rail origin plus a whole-pixel offset: the offset is the
 * card's target pixel less that origin.
 */
function cardLeft(index: number, pitch: number): number {
  return Math.round(RAIL_X + index * pitch) - (Math.round(RAIL_LEFT) + Math.round(RAIL_X - RAIL_LEFT));
}
const RAIL_X = RAIL_LEFT + RAIL_GUTTER;

function mergeRecent(...groups: Work[][]): Work[] {
  return groups.flat().sort((a, b) => new Date(b.added_at).getTime() - new Date(a.added_at).getTime());
}

export function workYear(work: Pick<Work, 'release_date'>): number | null {
  if (!work.release_date) return null;
  const year = new Date(work.release_date).getUTCFullYear();
  return Number.isFinite(year) && year > 0 ? year : null;
}

export function labelWithYear(label: string, work: Pick<Work, 'release_date'>): string {
  const year = workYear(work);
  return year === null ? label : `${label} · ${year}`;
}

export function workKindLabel(work: Pick<Work, 'kind'>, t: ReturnType<typeof useLanguage>['t']): string {
  switch (work.kind) {
    case 'site':
      return t('pages.home.workKind.site');
    case 'series':
      return t('pages.home.workKind.series');
    case 'artist':
      return t('pages.home.workKind.artist');
    default:
      return t('pages.home.workKind.movie');
  }
}

export function buildFallbackRails(
  items: ReadonlyArray<Work>,
  labels: {movies: string; series: string; music: string},
): HomeRail[] {
  const groups: HomeRail[] = [
    {id: 'fallback-movie', title: labels.movies, items: items.filter((w) => w.kind === 'movie')},
    {id: 'fallback-series', title: labels.series, items: items.filter((w) => w.kind === 'series')},
    {id: 'fallback-artist', title: labels.music, items: items.filter((w) => w.kind === 'artist')},
  ];
  return groups.filter((rail) => rail.items.length > 0);
}

const EMPTY: Work[] = [];

/** Where the focused title is after the rails changed; the nearest card to its old place when it is gone. */
export function followFocus(before: HomeRail[], after: HomeRail[], focus: {rail: number; item: number}): {rail: number; item: number} {
  const from = before[focus.rail];
  const work = from?.items[focus.item];
  if (after.length === 0) return focus;
  const sameRail = from ? after.findIndex((candidate) => candidate.id === from.id) : -1;
  const rail = sameRail >= 0 ? sameRail : Math.min(focus.rail, after.length - 1);
  const {items} = after[rail];
  const sameItem = work && sameRail >= 0 ? items.findIndex((candidate) => candidate.id === work.id) : -1;
  const item = sameItem >= 0 ? sameItem : Math.max(0, Math.min(focus.item, items.length - 1));
  return rail === focus.rail && item === focus.item ? focus : {rail, item};
}

/** Longest Home holds its first render for the On Deck detail calls (the web's `ON_DECK_WAIT_MS`). */
const ON_DECK_WAIT_MS = 2500;

export interface HomeScreenProps {
  /** Starts playback of a media file through the shell's player. */
  onPlay?: (mediaFileId: string, options?: PlayOptions) => void;
}

export function HomeScreen({onPlay}: HomeScreenProps): React.ReactElement {
  const navigation = useNavigation<NavigationProp<ParamListBase>>();
  const client = useApiClient();
  const token = useAccessToken(client);
  const baseUrl = client.resolveUrl('/');
  const {t, language} = useLanguage();
  const {colour, scheme} = useTheme();
  useTvBackNavigation();

  const railsState = useHomeRails(client, {lang: language}, {subscribe: onProgressSaved});
  const needsFallback = railsState.status === 'empty' || railsState.status === 'error';
  const fallbackState = useCatalogBrowse(
    client,
    {available_only: true, sort: 'recent', limit: 48},
    {enabled: needsFallback},
  );
  const siteState = useCatalogBrowse(client, {kind: 'site', available_only: true, sort: 'recent', limit: 36});
  const serverRails = railsState.status === 'ready' ? railsState.data.rails : [];
  const fallbackItems = fallbackState.status === 'ready' ? fallbackState.data.items : EMPTY;
  const siteItems = siteState.status === 'ready' ? siteState.data.items : EMPTY;

  const [onDeck, setOnDeck] = useState<OnDeckEntry[]>([]);
  const [onDeckSettled, setOnDeckSettled] = useState(false);
  const [progressRows, setProgressRows] = useState<WatchProgress[] | null>(null);
  const [stackedPlans, setStackedPlans] = useState<Map<string, ResumePlan>>(new Map());
  useEffect(() => {
    let latest = 0;
    // Home waits for On Deck, but never longer than the web does; later results still apply in place.
    const giveUp = setTimeout(() => setOnDeckSettled(true), ON_DECK_WAIT_MS);
    const load = (): void => {
      const mine = ++latest;
      loadOnDeck(client, {
        isActive: () => mine === latest,
        onProgress: setProgressRows,
        onStackedPlans: setStackedPlans,
        onEntries: (entries) => {
          setOnDeck(entries);
          setOnDeckSettled(true);
        },
      }).catch(() => {
        // Nothing to show yet is an empty rail; a failed re-read keeps what is on screen.
        if (mine === latest) setOnDeckSettled(true);
      });
    };
    load();
    // Home stays mounted under the player, so coming back from a title is not a new visit: read On Deck again.
    const unsubscribe = onProgressSaved(load);
    return () => {
      latest = -1;
      unsubscribe();
      clearTimeout(giveUp);
    };
  }, [client]);
  const onDeckByWork = useMemo(() => new Map(onDeck.map((entry) => [entry.work.id, entry])), [onDeck]);
  const progressByWork = useMemo(() => indexWatchProgressByWork(progressRows ?? []), [progressRows]);

  const rails = useMemo<HomeRail[]>(() => {
    const used = new Set<string>();
    const takeUnused = (source: Work[], count: number): Work[] => {
      const taken: Work[] = [];
      for (const work of source) {
        if (used.has(work.id)) continue;
        used.add(work.id);
        taken.push(work);
        if (taken.length >= count) break;
      }
      return taken;
    };
    const all = mergeRecent(
      ...serverRails.map((rail) => rail.items as Work[]),
      fallbackItems as Work[],
      siteItems as Work[],
    );
    const onDeckItems = onDeck.map((entry) => entry.work);
    const activeServerRails: HomeRail[] =
      serverRails.length > 0
        ? serverRails.map((rail) => ({id: rail.id, title: rail.title, items: rail.items as Work[]}))
        : buildFallbackRails(fallbackItems as Work[], {
            movies: t('pages.home.workKind.movie'),
            series: t('pages.home.workKind.series'),
            music: t('pages.home.workKind.artist'),
          });
    const definitions: HomeRail[] = [
      {
        id: 'primary',
        title: onDeckItems.length > 0 ? t('pages.home.rail.onDeck') : t('pages.home.rail.startWatching'),
        items: onDeckItems.length > 0 ? takeUnused(onDeckItems, 10) : takeUnused(all, 8),
      },
      ...activeServerRails,
      {id: 'sites-new', title: t('pages.home.rail.newSites'), items: takeUnused(siteItems as Work[], 12)},
      {id: 'sites-more', title: t('pages.home.rail.moreSites'), items: takeUnused(siteItems as Work[], 12)},
    ];
    return definitions.filter((rail) => rail.items.length > 0);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [railsState, fallbackState, siteState, onDeck, t]);

  const [focus, setFocus] = useState<{rail: number; item: number}>({rail: 0, item: 0});
  // On Deck is read again after playback and can come back in another order. The cards keep the native focus, which
  // raises no event, so the selection follows its title here.
  const [focusedRails, setFocusedRails] = useState(rails);
  if (focusedRails !== rails) {
    setFocusedRails(rails);
    setFocus(followFocus(focusedRails, rails, focus));
  }
  // Settings > Appearance > Home screen artwork; re-read whenever Home is shown again.
  const [homeView, setHomeView] = useState(readHomeView);
  const [artworkSize, setArtworkSize] = useState<ArtworkSize>(() => readArtworkSize() ?? 'medium');
  useEffect(() => navigation.addListener('focus', () => {
    setHomeView(readHomeView());
    setArtworkSize(readArtworkSize() ?? 'medium');
  }), [navigation]);
  const layout = useMemo(() => homeLayout(homeView, artworkSize), [homeView, artworkSize]);
  const [actionsWork, setActionsWork] = useState<Work | null>(null);
  const [playlistWork, setPlaylistWork] = useState<Work | null>(null);
  const [stackChooser, setStackChooser] = useState<{work: Work; plan: ResumePlan} | null>(null);
  useBackLayer(stackChooser !== null, () => setStackChooser(null));
  const onTop = useOnTop();
  useRemoteKey((key, raw) => {
    if (onTop && key === 'menu' && raw.eventKeyAction === 0 && !actionsWork && !stackChooser) {
      const work = rails[focus.rail]?.items[focus.item];
      if (work) setActionsWork(work);
    }
  });
  const selected = rails[focus.rail]?.items[focus.item] ?? rails[0]?.items[0];
  // A late On Deck answer rebuilds the rails and unmounts the focused card, which leaves nothing focused and the remote
  // dead. Put focus back on the selected card whenever the rails change and focus was lost (web keeps it in place).
  const selectedCardRef = useRef<View>(null);
  useDefaultFocus(selectedCardRef);

  const railY = useRef(new Animated.Value(0)).current;
  // The rails scroll through their LEFT offset (JS-driven), not a transform: Vega's focus engine measures layout frames and
  // ignores transforms, so a transform made UP and DOWN land on the same index instead of the card visually above or below.
  const railLeft = u(RAIL_X - RAIL_LEFT);
  const scrollXs = useRef<Animated.Value[]>([]).current;
  const scrollXFor = (rail: number): Animated.Value => {
    while (scrollXs.length <= rail) scrollXs.push(new Animated.Value(railLeft));
    return scrollXs[rail];
  };
  useEffect(() => {
    Animated.timing(railY, {toValue: focus.rail === 0 ? 0 : layout.centredHeadingY - layout.firstHeadingY - focus.rail * layout.railPitch, duration: 220, easing: Easing.out(Easing.cubic), useNativeDriver: NATIVE_DRIVER}).start();
  }, [focus.rail, railY, layout.railPitch, layout.centredHeadingY, layout.firstHeadingY]);
  const scrollTargets = useRef<number[]>([]);
  const [scrolled, setScrolled] = useState<number[]>([]);
  // Stable, so the memoised cards and rails do not re-render on every focus move.
  const focusItem = useCallback((rail: number, item: number): void => {
    setFocus((current) => (current.rail === rail && current.item === item ? current : {rail, item}));
    const visible = 1920 - RAIL_X;
    const left = item * layout.cardPitch;
    let target = scrollTargets.current[rail] ?? 0;
    if (left + layout.cardW + 46 > target + visible) target = left + layout.cardW + 46 - visible;
    if (left < target + 8) target = Math.max(0, left - 8);
    scrollTargets.current[rail] = target;
    setScrolled((current) => {
      if ((current[rail] ?? 0) === target) return current;
      const next = [...current];
      next[rail] = target;
      return next;
    });
    while (scrollXs.length <= rail) scrollXs.push(new Animated.Value(railLeft));
    Animated.timing(scrollXs[rail], {toValue: railLeft - u(target), duration: 220, easing: Easing.out(Easing.cubic), useNativeDriver: false}).start();
  }, [scrollXs, railLeft, layout.cardPitch, layout.cardW]);
  const latest = useRef({focus, onTop, focusItem});
  latest.current = {focus, onTop, focusItem};
  useEffect(() => {
    // A page above Home has the remote: Home, still mounted under it, must not take the focus.
    if (latest.current.onTop && !getFocusedTag()) focusNode(selectedCardRef);
    // The rail scrolls to where the selected card now is.
    latest.current.focusItem(latest.current.focus.rail, latest.current.focus.item);
  }, [rails]);
  const openWork = useCallback((work: Work) => navigation.navigate(ROUTES.workDetail, {workId: work.id, backTo: ROUTES.home}), [navigation]);
  const openStack = useCallback((work: Work, plan: ResumePlan) => setStackChooser({work, plan}), []);
  const playResumeOption = useCallback(
    (work: Work, option: ResumePlan['options'][number]) => {
      setStackChooser(null);
      // Best effort: the answer must never hold back the playback the viewer asked for.
      client
        .recordResumeChoice(work.id, option)
        .then((updated) =>
          setStackedPlans((current) => {
            const next = new Map(current);
            if (isStackedPlan(updated)) next.set(work.id, updated);
            else next.delete(work.id);
            return next;
          }),
        )
        .catch(() => undefined);
      onPlay?.(option.media_file_id, {title: option.title ? `${work.title} · ${option.title}` : work.title});
    },
    [client, onPlay],
  );

  const homeSettled =
    onDeckSettled && (railsState.status === 'ready' || railsState.status === 'empty' || railsState.status === 'error') && siteState.status !== 'idle' && siteState.status !== 'loading';
  if (!selected || !homeSettled) {
    return <Stage />;
  }
  const selectedOnDeck = focus.rail === 0 && rails[0]?.id === 'primary' ? onDeckByWork.get(selected.id) : undefined;
  const selectedEpisode = selectedOnDeck?.episode;
  const pad = (n: number): string => String(n).padStart(2, '0');
  const featureTitle =
    selectedEpisode?.detail.episode.title ??
    (selectedEpisode ? t('pages.home.episodeLabel', {number: selectedEpisode.detail.episode.episode_number}) : selected.title);
  const featureOverview = selectedEpisode?.detail.episode.overview ?? selected.overview ?? t('pages.home.noSynopsis');
  const kicker = selectedEpisode
    ? t('pages.home.episodeProvider', {title: selected.title, season: pad(selectedEpisode.seasonNumber), episode: pad(selectedEpisode.detail.episode.episode_number)})
    : t('pages.home.kindGenre', {kind: workKindLabel(selected, t), genre: selected.genres[0] ?? t('pages.home.defaultGenre')});

  const artKind = preferredArtworkKind(selected, ['backdrop', 'poster']);
  const artUri = artKind ? workArtworkUrl(baseUrl, selected.id, artKind) : undefined;
  const dark = scheme === 'dark';
  // The web details panel's --dp-soft: ink 88% over the surface.
  const soft = blend(colour.ink, colour.surface, 0.88);

  return (
    <Stage artUri={artUri} accessToken={token}>
      <Box x={PAGE_START} y={HERO_TOP} w={455}>
        <T size={12.288} weight={860} ls={0.983} color={dark ? '#eaa6b6' : '#821e36'} upper lh={18.4}>
          {kicker}
        </T>
        <View style={{marginTop: u(HERO_PROVIDER_GAP)}}>
          <BalancedT key={featureTitle} width={373.2} size={69.12} weight={560} ls={-4.9766} lh={62.2} color={colour.ink}>
            {featureTitle}
          </BalancedT>
        </View>
        <FeatureRuntime workId={selected.id} color={soft} />
        <View style={{marginTop: u(HERO_COPY_GAP), width: u(324)}}>
          <T size={12.864} weight={600} lh={20.3} color={soft} lines={5}>
            {featureOverview}
          </T>
        </View>
      </Box>

      <RailFrost dark={dark} soft={colour.surfaceSoft} strong={colour.surfaceStrong} />

      <Box x={RAIL_LEFT} y={0} w={RAIL_WIDTH} h={1080} style={{overflow: 'hidden'}} pointerEvents="box-none">
        <Animated.View style={{transform: [{translateY: railY}]}} pointerEvents="box-none">
          {rails.map((rail, railIndex) => (
            <HomeRailRow
              key={rail.id}
              rail={rail}
              railIndex={railIndex}
              active={railIndex === focus.rail}
              focusedItem={railIndex === focus.rail ? focus.item : -1}
              ringHidden={actionsWork !== null || stackChooser !== null}
              scrolled={scrolled[railIndex] ?? 0}
              scrollX={scrollXFor(railIndex)}
              onDeckByWork={onDeckByWork}
              stackedPlans={rail.id === 'primary' ? stackedPlans : undefined}
              progressByWork={progressByWork}
              progressReady={progressRows !== null}
              baseUrl={baseUrl}
              token={token}
              cardRef={selectedCardRef}
              onFocusItem={focusItem}
              onOpen={openWork}
              onOpenStack={openStack}
              onActions={setActionsWork}
              layout={layout}
            />
          ))}
        </Animated.View>
      </Box>
      {/* The web's page scroller fades its end edge (--page-edge-fade-size) while more rails continue below. */}
      <EdgeFade side="bottom" active={focus.rail < rails.length - 1} x={RAIL_LEFT} y={0} w={RAIL_WIDTH} h={1080} />
      {actionsWork ? (
        <ActionsDrawer
          work={actionsWork}
          onClose={() => setActionsWork(null)}
          onOpen={() => openWork(actionsWork)}
          onAddToPlaylist={() => {
            setPlaylistWork(actionsWork);
            setActionsWork(null);
          }}
        />
      ) : null}
      {playlistWork ? <PlaylistSheet workId={playlistWork.id} onClose={() => setPlaylistWork(null)} onAdded={() => setPlaylistWork(null)} /> : null}
      {stackChooser ? (
        <View
          accessibilityRole="menu"
          style={{
            position: 'absolute',
            left: 0,
            top: 0,
            right: 0,
            bottom: 0,
            backgroundColor: 'rgba(0, 0, 0, 0.65)',
            alignItems: 'center',
            justifyContent: 'center',
          }}
        >
          <View
            style={{
              width: u(640),
              maxHeight: u(820),
              borderRadius: u(16),
              backgroundColor: colour.surface,
              padding: u(32),
            }}
          >
            <TvFocusScope autoFocus trap={['up', 'down', 'left', 'right']}>
              <T size={12} weight={700} ls={0.8} upper color={dark ? '#eaa6b6' : '#821e36'} lh={18}>
                {t('components.resumeChooser.subtitle')}
              </T>
              <View style={{marginTop: u(6), marginBottom: u(18)}}>
                <T size={24} weight={650} color={colour.ink} lh={30}>
                  {t('components.resumeChooser.title', {title: stackChooser.work.title})}
                </T>
              </View>
              {stackChooser.plan.options.map((option, index) => (
                <Pressable
                  key={`${option.kind}:${option.episode_id}`}
                  hasTVPreferredFocus={index === 0}
                  accessibilityRole="button"
                  accessibilityLabel={`${option.label}${option.title ? ` · ${option.title}` : ''}`}
                  onPress={() => playResumeOption(stackChooser.work, option)}
                  style={{
                    marginBottom: u(10),
                    paddingVertical: u(14),
                    paddingHorizontal: u(18),
                    borderRadius: u(10),
                    backgroundColor: colour.surfaceSoft,
                    borderWidth: 1,
                    borderColor: colour.lineStrong,
                  }}
                >
                  <T size={11} weight={600} upper color={colour.inkMuted} lh={16}>
                    {option.kind.replace(/_/g, ' ')}
                  </T>
                  <T size={15} weight={610} color={colour.ink} lh={22} lines={2}>
                    {option.title ? `${option.label} · ${option.title}` : option.label}
                  </T>
                  {option.kind === 'unfinished' ? (
                    <View style={{marginTop: u(6), height: u(4), borderRadius: u(2), backgroundColor: 'rgba(255,255,255,0.16)'}}>
                      <View
                        style={{
                          width: `${Math.max(0, Math.min(100, option.progress_percent))}%`,
                          height: '100%',
                          borderRadius: u(2),
                          backgroundColor: '#cf3157',
                        }}
                      />
                    </View>
                  ) : null}
                </Pressable>
              ))}
              <Pressable
                accessibilityRole="button"
                accessibilityLabel={t('components.resumeChooser.cancel')}
                onPress={() => setStackChooser(null)}
                style={{
                  marginTop: u(8),
                  paddingVertical: u(12),
                  paddingHorizontal: u(18),
                  borderRadius: u(10),
                  borderWidth: 1,
                  borderColor: colour.lineStrong,
                  alignSelf: 'flex-start',
                }}
              >
                <T size={14} weight={600} color={colour.ink} lh={20}>
                  {t('components.resumeChooser.cancel')}
                </T>
              </Pressable>
            </TvFocusScope>
          </View>
        </View>
      ) : null}
    </Stage>
  );
}

/** The web Home feature's runtime line ("2h 17m"), from the focused title's detail; nothing until it arrives. */
function FeatureRuntime({workId, color}: {workId: string; color: string}): React.ReactElement | null {
  const client = useApiClient();
  const {t} = useLanguage();
  const state = useWorkDetail(client, workId);
  const label = state.status === 'ready' ? runtimeLabel(state.data.runtime_ms, t) : null;
  if (!label) return null;
  return (
    <View style={{marginTop: u(22.6)}}>
      <T size={12.864} weight={600} lh={18} color={color} lines={1}>
        {label}
      </T>
    </View>
  );
}

/** A rail heading. The active one grows 16% from its left edge and rises 1 px, as the web's `.tv-media-track.is-active h2` does. */
function RailHeading({title, x, y, active, colour}: {title: string; x: number; y: number; active: boolean; colour: string}): React.ReactElement {
  const [width, setWidth] = useState(0);
  return (
    <View
      onLayout={(event) => setWidth(event.nativeEvent.layout.width)}
      style={{
        position: 'absolute',
        left: u(x),
        top: u(y),
        transform: active ? [{translateX: width * 0.08}, {translateY: 2.2}, {scale: 1.16}] : [],
      }}
    >
      <T heading size={17.664} weight={610} ls={-0.53} lh={26.5} color={colour}>
        {title}
      </T>
    </View>
  );
}

/**
 * Cards mounted either side of the visible window. A rail holds up to a dozen cards of several views each; mounting them
 * all made every frame cost thousands of view updates on Vega, so focus lagged behind the remote.
 */
const WINDOW_BEFORE = 1;
const WINDOW_AFTER = 5;

/** The cards to mount for a rail scrolled by `scrolled` px: `[first, last]` indices, always including the focused card. */
export function railWindow(count: number, scrolled: number, focusedItem: number, pitch = 352.1): [number, number] {
  const first = Math.floor(scrolled / pitch);
  let lo = Math.max(0, first - WINDOW_BEFORE);
  let hi = Math.min(count - 1, first + WINDOW_AFTER);
  if (focusedItem >= 0) {
    lo = Math.min(lo, focusedItem);
    hi = Math.max(hi, Math.min(count - 1, focusedItem + 1));
  }
  return [lo, hi];
}

interface HomeRailRowProps {
  rail: HomeRail;
  railIndex: number;
  active: boolean;
  /** The focused card's index when this is the active rail, otherwise -1. */
  focusedItem: number;
  /** The title actions drawer is open: web drops the card's focus ring behind it. */
  ringHidden: boolean;
  scrolled: number;
  scrollX: Animated.Value;
  onDeckByWork: Map<string, OnDeckEntry>;
  stackedPlans?: Map<string, ResumePlan>;
  progressByWork: Map<string, WatchProgress>;
  progressReady: boolean;
  baseUrl: string;
  token: string | undefined;
  cardRef: React.Ref<View>;
  onFocusItem: (rail: number, item: number) => void;
  onOpen: (work: Work) => void;
  onOpenStack: (work: Work, plan: ResumePlan) => void;
  onActions: (work: Work) => void;
  layout: HomeLayout;
}

/** One rail: heading, windowed cards and edge fades. Memoised so a focus move re-renders only the two rails involved. */
const HomeRailRow = memo(function HomeRailRow(props: HomeRailRowProps): React.ReactElement {
  const {rail, railIndex, active, focusedItem, ringHidden, scrolled, scrollX, onDeckByWork, stackedPlans, progressByWork, progressReady, baseUrl, token, cardRef, onFocusItem, onOpen, onOpenStack, onActions, layout} = props;
  const {t} = useLanguage();
  const {colour} = useTheme();
  const headingY = layout.firstHeadingY + railIndex * layout.railPitch;
  const fadeExtra = layout.cardH - layout.artH;
  const [lo, hi] = railWindow(rail.items.length, scrolled, focusedItem, layout.cardPitch);
  return (
    <View pointerEvents="box-none">
      <RailHeading title={rail.title} x={RAIL_X - RAIL_LEFT} y={headingY} active={active} colour={colour.ink} />
      <Animated.View
        style={{
          position: 'absolute',
          left: scrollX,
          top: u(headingY + 26.5 + 17.28 + 18),
          width: u(rail.items.length * layout.cardPitch),
          height: u(layout.cardH),
        }}
      >
        {rail.items.slice(lo, hi + 1).map((work, offset) => {
          const itemIndex = lo + offset;
          const entry = rail.id === 'primary' ? onDeckByWork.get(work.id) : undefined;
          const stackedPlan = rail.id === 'primary' ? stackedPlans?.get(work.id) : undefined;
          const episode = entry?.episode;
          const cardTitle = episode?.detail.episode.title ?? (episode ? t('pages.home.episodeLabel', {number: episode.detail.episode.episode_number}) : work.title);
          const subtitle = episode
            ? t('pages.home.episodeProvider', {title: work.title, season: pad2(episode.seasonNumber), episode: pad2(episode.detail.episode.episode_number)})
            : labelWithYear(workKindLabel(work, t), work);
          const selected = itemIndex === focusedItem;
          return (
            <HomeCard
              key={work.id}
              work={work}
              mediaFileId={episode?.detail.media_file_id ?? undefined}
              title={cardTitle}
              progress={entry?.progress ?? progressByWork.get(work.id)}
              progressReady={progressReady}
              stackedPlan={stackedPlan}
              first={railIndex === 0 && itemIndex === 0}
              last={itemIndex === rail.items.length - 1}
              cardRef={selected ? cardRef : undefined}
              index={itemIndex}
              railIndex={railIndex}
              baseUrl={baseUrl}
              token={token}
              selected={selected && !ringHidden}
              onFocusItem={onFocusItem}
              onOpen={onOpen}
              onOpenStack={onOpenStack}
              onActions={onActions}
              subtitle={subtitle}
              layout={layout}
            />
          );
        })}
      </Animated.View>
      <EdgeFade kind="gutter" tint side="left" active={scrolled > 0} x={0} y={headingY + 26.5} w={RAIL_WIDTH} h={layout.artH + fadeExtra + 47} size={RAIL_GUTTER} />
      <EdgeFade
        kind="mask"
        side="right"
        active={rail.items.length * layout.cardPitch - scrolled > 1920 - RAIL_X + 8}
        x={0}
        y={headingY + 44}
        w={RAIL_WIDTH}
        h={layout.artH + 60}
        size={70}
        solid={8}
      />
    </View>
  );
});

const pad2 = (n: number): string => String(n).padStart(2, '0');

const HomeCard = memo(function HomeCard(props: {
  work: Work;
  /** The on-deck episode's media file: the card shows a frame from it, as the web's thumbnail view does. */
  mediaFileId?: string;
  title: string;
  progress: WatchProgress | undefined;
  progressReady: boolean;
  stackedPlan?: ResumePlan;
  first: boolean;
  /** The last card of its rail: RIGHT stops here, as on the web, instead of jumping to a card in another rail. */
  last: boolean;
  cardRef?: React.Ref<View>;
  index: number;
  railIndex: number;
  baseUrl: string;
  token: string | undefined;
  selected: boolean;
  subtitle: string;
  layout: HomeLayout;
  onFocusItem: (rail: number, item: number) => void;
  onOpen: (work: Work) => void;
  onOpenStack: (work: Work, plan: ResumePlan) => void;
  onActions: (work: Work) => void;
}): React.ReactElement {
  const {work, mediaFileId, title, progress, progressReady, stackedPlan, first, last, cardRef, index, railIndex, baseUrl, token, selected, subtitle, layout, onFocusItem, onOpen, onOpenStack, onActions} = props;
  const {t} = useLanguage();
  const onFocus = useCallback((event: {nativeEvent: {target: number}}) => {
    reportFocus(work.title, {rail: railIndex, index}, undefined, event.nativeEvent.target);
    onFocusItem(railIndex, index);
  }, [onFocusItem, railIndex, index, work.title]);
  const selfRef = useRef<View | null>(null);
  const [selfTag, setSelfTag] = useState<number | undefined>(undefined);
  const setRefs = useCallback(
    (node: View | null) => {
      selfRef.current = node;
      if (typeof cardRef === 'function') cardRef(node);
      else if (cardRef) (cardRef as React.MutableRefObject<View | null>).current = node;
      if (last && node) setSelfTag(findNodeHandle(node) ?? undefined);
    },
    [cardRef, last],
  );
  const onPress = useCallback(() => {
    if (stackedPlan) {
      onOpenStack(work, stackedPlan);
    } else {
      onOpen(work);
    }
  }, [onOpen, onOpenStack, stackedPlan, work]);
  const onLongPress = useCallback(() => onActions(work), [onActions, work]);
  const {colour, scheme} = useTheme();
  const stackCount = stackedPlan?.options.length ?? 0;
  const isStacked = stackCount > 1;
  const kind = preferredArtworkKind(work, layout.cover ? ['poster', 'backdrop'] : ['backdrop', 'poster']);
  const uri = mediaFileId && !layout.cover ? mediaThumbnailUrl(baseUrl, mediaFileId) : kind ? workArtworkUrl(baseUrl, work.id, kind) : undefined;
  return (
    <Pressable
      ref={setRefs}
      {...(last && selfTag !== undefined ? ({nextFocusRight: selfTag} as object) : {})}
      accessibilityRole="button"
      accessibilityLabel={work.title}
      {...lx('link', `${work.title} ${subtitle}`)}
      hasTVPreferredFocus={first}
      onFocus={onFocus}
      onPress={onPress}
      onLongPress={onLongPress}
      // The web link ends under the title line; the meta line below it hangs out of the box.
      style={{position: 'absolute', top: 0, left: u(cardLeft(index, layout.cardPitch)), width: u(Math.floor(layout.cardW)), height: u(layout.artH + 11.25 + 17.9)}}
    >
      {isStacked ? (
        <>
          <View
            pointerEvents="none"
            style={{
              position: 'absolute',
              top: u(-6),
              left: u(16),
              right: u(16),
              height: u(layout.artH),
              borderRadius: u(10),
              backgroundColor: blend(colour.ink, colour.surfaceSoft, 0.13),
            }}
          />
          <View
            pointerEvents="none"
            style={{
              position: 'absolute',
              top: u(-3),
              left: u(8),
              right: u(8),
              height: u(layout.artH),
              borderRadius: u(10),
              backgroundColor: blend(colour.ink, colour.surfaceSoft, 0.24),
            }}
          />
        </>
      ) : null}
      <MediaFocus variant="home" focused={selected} width={Math.floor(layout.cardW)} height={layout.artH} radius={12.48}>
        <View style={{width: '100%', height: '100%', backgroundColor: colour.surfaceSoft}}>
          <ArtworkImage uri={uri} accessToken={token} style={{width: '100%', height: '100%'}} resizeMode="cover" />
          <WatchState progress={progress} showUnwatched={progressReady && !isStacked} />
          {isStacked ? (
            <View
              style={{
                position: 'absolute',
                top: u(8),
                left: u(8),
                paddingHorizontal: u(9),
                paddingVertical: u(3),
                borderRadius: u(999),
                backgroundColor: 'rgba(8, 8, 10, 0.72)',
              }}
            >
              <T size={9} weight={600} ls={0.36} color="#ffffff" lh={13} lines={1}>
                {t('pages.home.resumeOptions', {count: stackCount})}
              </T>
            </View>
          ) : null}
        </View>
      </MediaFocus>
      <View style={{marginTop: u(11.25), paddingHorizontal: u(1.9)}}>
        <CardCaption focused={selected} variant="home" artH={layout.artH} gap={11.25}>
          <T size={11.904} weight={610} ls={-0.17856} color={selected ? focusInk(scheme) : colour.ink} lh={17.9} lines={1}>
            {title}
          </T>
          <View style={{marginTop: u(4)}}>
            <T size={8.832} weight={400} color={selected ? focusInk(scheme) : colour.inkMuted} lh={11.5} lines={1}>
              {subtitle}
            </T>
          </View>
        </CardCaption>
      </View>
    </Pressable>
  );
});
