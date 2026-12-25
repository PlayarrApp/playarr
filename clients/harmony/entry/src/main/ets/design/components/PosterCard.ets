/**
 * The shared landscape/cover content card (brief section 2, component tree:
 * "Landscape/cover content card: artwork, progress bar, title, subtitle,
 * focus behaviour") -- used for home-rail cards, rail-panel cards and
 * title/episode cards alike. Artwork FETCHING is a later slice's job
 * (`data/ArtworkRepository.ets`); this component only ever RENDERS whatever
 * `PixelMap` (or nothing yet, i.e. a loading placeholder) its caller
 * supplies via the `artwork` prop.
 *
 * ## Focus treatment (brief 5.8, `design/components/FocusLift.ets`)
 *
 * `variant` selects which brief-5.8 delta this card uses:
 * - `'home'` (default) -- `FOCUS_LIFT.homeCard` (`translateY(-6)`, art
 *   `scale(1.025)`), the brief-5.6 "Card art (home)" shadow pair, and
 *   `INTERACTION_CARD_MS` (220ms, "cards/buttons/rail headings").
 * - `'titleEpisode'` -- `FOCUS_LIFT.titleEpisodeCard` (`translateY(-7)`,
 *   art `scale(1.025)`), the brief-5.6 "Title/episode" shadow pair, and
 *   `INTERACTION_TITLE_CARD_MS` (260ms), per `FocusLift.ets`'s own header
 *   comment ("INTERACTION_TITLE_CARD_MS for title/episode cards").
 *
 * `translateY` lifts the WHOLE card (artwork + title + subtitle); `scale`
 * and the shadow upgrade apply to the ARTWORK frame only -- exactly the
 * brief 5.8 table's split ("home card | translateY(-6), art scale(1.025),
 * shadow upgraded"). `activeRailFactor` (default
 * `FocusLift.DEFAULT_ACTIVE_RAIL_FACTOR`) is multiplied in via
 * `effectiveFocusPercent` so a card "selected" inside a rail that does not
 * itself hold focus renders at rest -- the caller (a rail component, a
 * later slice) is responsible for passing its own live focus state down.
 *
 * **No focus ring on the TV.** Only the lift/scale/shadow delta, per brief 5.8's "a lift, not a ring" and brief 6.3's PosterCard
 * acceptance note. The phone draws web's ring and glow over the art (an overlay, so nothing shifts).
 *
 * `Image` defaults to `focusable: false` on HarmonyOS even though it is
 * visually focusable (brief 6.3) -- a poster grid built from bare `Image`s
 * is completely untraversable by D-pad. This component calls
 * `.focusable(true)` explicitly on its own root so the validator's source
 * contract check (`checks/contract.mjs`) and real D-pad traversal both see
 * it.
 *
 * ## Shadows (brief 5.6)
 *
 * The two-layer "Card art" shadows are copied verbatim as `{offsetY,
 * radius, alpha}` triples and cross-faded continuously from rest to
 * focused via linear interpolation on `effectiveFocusPercent(...)`,
 * applied through ArkUI's `.shadow()`, which takes ONE `ShadowOptions` (there is no array overload). The artwork carries the
 * first layer; on the phone an opaque same-sized underlay behind it carries the second, so both composite as on web. The TV
 * keeps the first layer only. The tint
 * colour is `rgba(56,38,33,·)` in brief 5.6 with no stated dark-mode
 * variant (unlike the separate, more generic `shadowSoft`/`shadowFocus`
 * pair in 5.1/5.2, which DO flip to black in dark mode) -- so it is read
 * here as `core/Tokens.ts`'s `LightColors.ink` (same `r,g,b`, `56,38,33`)
 * with a brief-specified alpha override, rather than a fresh re-typed
 * `{r,g,b}` literal, and is applied unconditionally in both themes.
 *
 * ## Sizing (brief 5.10 "Card and rail metrics")
 *
 * `width`/`height` and `artworkRadius` default to the single most common
 * case -- a TV-profile home-rail landscape (16:9) card, sized from
 * `TvGeometry.homeRailCardWidthLandscape` (219) scaled live via
 * `design/Metrics.ets`'s `tv()` -- exactly the same "TV default, caller
 * overrides for every other placement" idiom `PlayarrLogo.ets` already
 * establishes for `size`. Every other placement (cover/2:3 rails,
 * rail-panel cards at 230, the touch profile's 150/172/118 widths, a
 * `'titleEpisode'` card's own layout) is expected to pass explicit
 * `width`/`height` sourced from `TvGeometry`/`TouchGeometry` via
 * `design/Metrics.ets`. `artworkRadius` defaults to `-1` ("unset") and is
 * resolved against `variant` at render time (`Radii.homeCardArtworkTv` for
 * `'home'`, `Radii.titleEpisodeCard` for `'titleEpisode'`) rather than a
 * single static default, since the correct radius genuinely depends on
 * which variant the caller picked -- a touch-profile home card still
 * overrides explicitly with `Radii.homeCardArtworkTouch`.
 *
 * Card title/subtitle sizes (11/9 at the TV profile, brief 5.4's "card
 * title"/"card subtitle" row) have no matching field in `core/Tokens.ts`
 * (there is no typography table yet) -- named constants below are the same
 * documented exception `design/Motion.ets` and
 * `design/components/AsyncState.ets` already establish for brief literals
 * outside Tokens.ts's current scope. Touch-profile callers pass
 * `titleFontSize`/`subtitleFontSize` overrides (12/10, brief 5.4's "Touch
 * profile sizes").
 *
 * The progress-bar overlay has no colour/thickness spec of its own
 * anywhere in the brief; it reuses two already-real tokens rather than
 * inventing new ones -- fill = `BRAND_PINK` (brief 5.3: "`--player-accent`
 * (all player chrome: progress fill, ...)", the same semantic role, since
 * continue-watching progress is playback progress), track =
 * `activeColors().line` (already exactly `ink @ 14%/11%`, a natural hairline
 * tone for an unfilled track). Only the bar's thickness
 * (`PROGRESS_BAR_HEIGHT`) is a genuinely new, undocumented-in-brief UI
 * constant, named below in the same spirit as `AsyncState.ets`'s
 * `SPINNER_BORDER_WIDTH`.
 */

import { nunito, nunitoAt, webLineHeight } from '../Typography';
import { image } from '@kit.ImageKit';
import { activeColors, resolvedThemeMode, toResourceColor, toResourceColorWithAlpha } from '../Theme';
import type { ThemeModeSetting } from '../Theme';
import { isTvMetrics, tv } from '../Metrics';
import { INTERACTION_CURVE, INTERACTION_CARD_MS, INTERACTION_TITLE_CARD_MS } from '../Motion';
import { BRAND_PINK, BRAND_PINK_SOFT, Spacing, Radii, LightColors, TvGeometry } from '../../core/Tokens';
import { SERIES_EPISODE_CAPTION_TITLE_GAP, SERIES_EPISODE_CAPTION_TOP_PADDING } from '../../core/SeriesEpisodePresentation';
import { NonEmptyComponentIdModifier } from '../ComponentMeasurement';
import { FOCUS_LIFT, effectiveFocusPercent, DEFAULT_ACTIVE_RAIL_FACTOR } from './FocusLift';
import type { FocusLiftDelta } from './FocusLift';
import { Skeleton } from './Skeleton';

/** Which brief-5.8 focus delta, brief-5.6 shadow pair and interaction
 * duration this card uses. See this file's header comment. */
/** `'grid'` is the TV Library grid card: the title/episode shadows and timing, with web's `.tv-title-grid` lift (translateY -5, card
 * 1.015 over the art's 1.025). */
export type PosterCardVariant = 'home' | 'titleEpisode' | 'grid';

/** One CSS `box-shadow` layer, copied as `{offsetY, radius, alpha}` rather
 * than a pre-built colour string so rest/focused values can be linearly
 * interpolated by `effectiveFocusPercent(...)` (see `shadowLayer()`
 * below). `offsetX` is always 0 in every brief-5.6 value used here. */
interface ShadowLayerSpec {
  offsetY: number;
  radius: number;
  alpha: number;
}

/** Brief 5.6, "Card art at rest (home)" / "Card art focused (home)". */
/** Web `.tv-title-card-copy` / `.tv-home-card` caption: 0.72rem under the art and 0.12rem in from the card edge (measured on the 2026-10-15
 * refs: caption rows 10 vp lower, text 2 vp further right than before). */
const TV_CAPTION_TOP_GAP: number = 8.55; // web: the caption sits 1.45 higher than the older 10
const TV_CAPTION_INSET: number = 2;
const FOCUS_RING_WIDTH: number = 3;
const HOME_SHADOW_REST: ShadowLayerSpec[] = [
  { offsetY: 10, radius: 22, alpha: 0.16 },
  { offsetY: 3, radius: 9, alpha: 0.1 },
];
// Phone only: ArkUI's blur draws lighter than CSS's, so the wide layer is stronger and wider (measured on the light static refs).
const PHONE_HOME_SHADOW_FOCUSED: ShadowLayerSpec[] = [
  { offsetY: 34, radius: 100, alpha: 0.7 },
  { offsetY: 11, radius: 22, alpha: 0.22 },
];
const HOME_SHADOW_FOCUSED: ShadowLayerSpec[] = [
  { offsetY: 26, radius: 52, alpha: 0.32 },
  { offsetY: 11, radius: 22, alpha: 0.22 },
];

/** Brief 5.6, "Title/episode rest" / "focused". */
const TITLE_EPISODE_SHADOW_REST: ShadowLayerSpec[] = [
  { offsetY: 10, radius: 20, alpha: 0.14 },
  { offsetY: 3, radius: 8, alpha: 0.1 },
];
const TITLE_EPISODE_SHADOW_FOCUSED: ShadowLayerSpec[] = [
  { offsetY: 24, radius: 48, alpha: 0.3 },
  { offsetY: 10, radius: 20, alpha: 0.2 },
];

/** Brief 5.4, TV column, "card title" / "card subtitle" row -- see this
 * file's header comment for why these are named constants rather than a
 * `core/Tokens.ts` field. */
// Web TV card caption (`.tv-home-card strong` 11.904/610, `small` 8.832/400, both full ink).
const CARD_TITLE_FONT_SIZE_TV: number = 11.904;
const CARD_SUBTITLE_FONT_SIZE_TV: number = 8.832;
const CARD_TITLE_FONT_WEIGHT: number = 600;

/** Not in the brief at all -- see this file's header comment. */
const PROGRESS_BAR_HEIGHT: number = 3;

/** Sentinel for `artworkRadius`'s "no override supplied" state -- every
 * real radius token is non-negative, so `-1` can never collide with one. */
const ARTWORK_RADIUS_UNSET: number = -1;

const UNSEEN_DOT_SIZE: number = 13;
const UNSEEN_DOT_INSET: number = 10.56;

@Component
export struct PosterCard {
  /** Selects the focus delta / shadow pair / interaction duration. */
  @Prop variant: PosterCardVariant = 'home';

  @Prop measurementId: string = '';
  @Prop imageMeasurementId: string = '';

  /** The artwork bitmap. `undefined` (the default) renders a `Skeleton`
   * placeholder -- artwork fetching is a later slice's job, this component
   * never fetches anything itself. */
  @Prop artwork: image.PixelMap | undefined = undefined;

  /** Card width in vp. Defaults to a TV-profile home-rail landscape card
   * (`TvGeometry.homeRailCardWidthLandscape`, scaled live via
   * `design/Metrics.ets`'s `tv()`) -- every other placement overrides
   * explicitly. See this file's header comment. */
  @Prop cardWidth: number = tv(TvGeometry.homeRailCardWidthLandscape);

  /** Artwork height in vp. Defaults to the same card at its brief-5.10
   * "16:9 landscape" aspect ratio. */
  @Prop cardHeight: number = Math.round((tv(TvGeometry.homeRailCardWidthLandscape) * 9) / 16);

  /** Artwork corner radius. `-1` (the default) means "resolve from
   * `variant`" -- see `resolvedArtworkRadius()` and this file's header
   * comment on why a single static default cannot be correct here. */
  @Prop artworkRadius: number = ARTWORK_RADIUS_UNSET;

  /** Continue-watching fraction in `[0, 1]`. A negative value (the
   * default) hides the progress-bar overlay entirely. */
  @Prop progress: number = -1;

  /** The card link's accessible name (web `aria-label`); empty uses the caption's own words. */
  @Prop accessibleName: string = '';

  /** The card link's own corner radius: web's Library and Detail cards carry 12, Home's none. */
  @Prop linkRadius: number = 0;

  /** Web `.tv-watch-unseen`: a 13 px brand dot with a white ring, 10.56 px in from the top right. */
  @Prop unseen: boolean = false;
  /** Number of resume options when this Continue Watching card represents a stacked series (`> 1`). */
  @Prop stackCount: number = 0;
  /** Localised badge label rendered on stacked Continue Watching cards (e.g. "2 ways to continue"). */
  @Prop stackBadgeLabel: string = '';
  /** Phone Library caption: medium weight, the muted ink (web phone grid). */
  @Prop softCaption: boolean = false;
  /** Phone: web focuses the first card on open, which paints its caption pure white (black in light). */
  @Prop focusedCaption: boolean = false;
  /** Phone: draw the focus ring and glow without real focus (the Previewer never reports it); web rings the next-up episode on open. */
  @Prop ringOn: boolean = false;

  @Prop title: string = '';
  @Prop subtitle: string = '';
  /** Optional series-card caption rendered before the episode title. */
  @Prop episodeCaption: string = '';
  /** Optional episode number rendered over the lower-right of the artwork. */
  @Prop episodeNumberOverlay: string = '';
  /** Dark wash over the artwork (0 for none): web dims video frames on the chapter cards. */
  @Prop artWash: number = 0;

  @Prop titleFontSize: number = CARD_TITLE_FONT_SIZE_TV;
  @Prop subtitleFontSize: number = CARD_SUBTITLE_FONT_SIZE_TV;

  /** `1` while the hosting rail itself holds focus, `0` otherwise --
   * see `design/components/FocusLift.ets`'s header comment. Cards that are
   * never rail-scoped (a library grid, a standalone card) pass the default
   * no-op multiplier. */
  @Prop activeRailFactor: number = DEFAULT_ACTIVE_RAIL_FACTOR;

  /** Called when the card is activated (D-pad OK / Enter / tap). Plain
   * (non-reactive) callback field -- functions are not observable state,
   * same pattern as `AsyncState.ets`'s `retry`. */
  onSelect: () => void = () => {};
  /** Called when the card gains focus (web TV Home moves its hero to the focused card). */
  onFocused: () => void = () => {};
  /** Holding OK (or a touch long press) opens the title actions, as web's long-press menu. The release that follows is not a click. */
  onLongPress: () => void = () => {};
  onArtworkAreaChanged: () => void = () => {};
  private longPressFired: boolean = false;

  // Tracked purely to force a re-render when the theme changes; the actual
  // colour decision always goes through design/Theme.ets's own resolver
  // functions (see that file's header comment for this pattern).
  @StorageProp('colorMode') private sysColorMode: ColorMode = ColorMode.LIGHT;
  @StorageProp('themeModeSetting') private themeSetting: ThemeModeSetting = 'system';

  private linkName(): string {
    if (this.accessibleName.length > 0) {
      return this.accessibleName;
    }
    return [this.episodeNumberOverlay, this.episodeCaption, this.title, this.subtitle].filter((part: string): boolean => part.length > 0).join(' ');
  }

  /** The unseen dot: web's 13 px on the TV; 9 vp, 7 in, on the phone grid. */
  private dotSize(): number {
    return this.softCaption || !isTvMetrics() ? 9 : tv(UNSEEN_DOT_SIZE);
  }

  private dotInset(): number {
    return this.softCaption || !isTvMetrics() ? 7 : tv(UNSEEN_DOT_INSET);
  }

  @State private focusPercent: number = 0;

  private isTitleEpisode(): boolean {
    return this.variant === 'titleEpisode' || this.variant === 'grid';
  }

  private resolvedArtworkRadius(): number {
    if (this.artworkRadius >= 0) {
      return this.artworkRadius;
    }
    return this.isTitleEpisode() ? Radii.titleEpisodeCard : Radii.homeCardArtworkTv;
  }

  private focusDelta(): FocusLiftDelta {
    if (this.variant === 'grid') {
      // the art alone takes the title/episode scale; the whole card (art and caption) takes the grid's, as web's link does
      return { translateY: FOCUS_LIFT.gridCard.translateY, scale: FOCUS_LIFT.titleEpisodeCard.scale };
    }
    return this.isTitleEpisode() ? FOCUS_LIFT.titleEpisodeCard : FOCUS_LIFT.homeCard;
  }

  private interactionDurationMs(): number {
    return this.isTitleEpisode() ? INTERACTION_TITLE_CARD_MS : INTERACTION_CARD_MS;
  }

  private setFocused(focused: boolean): void {
    // `durationMs` is read into a local first (rather than inlining
    // `this.interactionDurationMs()` as the object literal's `duration`
    // value) purely to keep `checks/arkts.mjs`'s lexical scan -- which
    // naively flags any `key: this` sequence as ArkTS's banned "'this'
    // used as a type" (`:\s*this\b`) -- from misreading an ordinary
    // object-literal property value as a type position.
    const durationMs = this.interactionDurationMs();
    this.getUIContext().animateTo({ duration: durationMs, curve: INTERACTION_CURVE }, () => {
      this.focusPercent = focused ? 1 : 0;
    });
  }

  private effective(): number {
    return effectiveFocusPercent(this.focusPercent, this.activeRailFactor);
  }

  /** The touch reference retains focused shadow and ring on the selected
   * card, while suppressing the lift and scale used for actual remote focus. */
  private visualFocus(): number {
    return Math.max(this.effective(), this.ringOn ? 1 : 0);
  }

  private cardTranslateY(): number {
    const dy = this.focusDelta().translateY ?? 0;
    return dy * this.effective();
  }

  /** Web `.tv-title-grid` link scale: the grid card scales as a whole around the art's own scale. */
  private cardScale(): number {
    return this.variant === 'grid' ? 1 + (FOCUS_LIFT.gridCard.scale - 1) * this.effective() : 1;
  }

  private artworkScale(): number {
    const delta = this.focusDelta();
    return 1 + (delta.scale - 1) * this.effective();
  }

  private lerp(from: number, to: number, t: number): number {
    return from + (to - from) * t;
  }

  /** ArkUI's `.shadow()` takes a single `ShadowOptions` (there is no array overload), so the dominant (first, wider) layer is
   * the artwork's own shadow. On the phone, the tight second layer of web's two-layer `box-shadow` is drawn by an opaque,
   * same-sized underlay behind the artwork (`secondShadowLayer()`); the TV keeps its one layer. */
  private shadowLayer(): ShadowOptions {
    return this.shadowAt(0);
  }

  private secondShadowLayer(): ShadowOptions {
    return this.shadowAt(1);
  }

  private shadowAt(layer: number): ShadowOptions {
    const rest = this.isTitleEpisode() ? TITLE_EPISODE_SHADOW_REST : HOME_SHADOW_REST;
    const focused = this.isTitleEpisode() ? TITLE_EPISODE_SHADOW_FOCUSED : (isTvMetrics() ? HOME_SHADOW_FOCUSED : PHONE_HOME_SHADOW_FOCUSED);
    const t = this.visualFocus();
    // Every lerp result is read into a local first, then referenced by
    // name inside the object literals below -- see `setFocused()`'s
    // comment on why an object-literal value must never start with
    // `this.` directly.
    const offsetY0 = this.lerp(rest[layer].offsetY, focused[layer].offsetY, t);
    const radius0 = this.lerp(rest[layer].radius, focused[layer].radius, t);
    const alpha0 = this.lerp(rest[layer].alpha, focused[layer].alpha, t);
    const first: ShadowOptions = {
      offsetX: 0,
      offsetY: offsetY0,
      radius: radius0,
      color: toResourceColorWithAlpha(LightColors.ink, alpha0),
    };
    return first;
  }

  /** Web's focus ring colour: the soft brand pink in dark, the strong brand crimson in light. */
  private focusRingColor(alpha: number): string {
    return resolvedThemeMode() === 'dark' ? toResourceColorWithAlpha(BRAND_PINK_SOFT, alpha) : toResourceColorWithAlpha({ r: 165, g: 39, b: 69, a: 1 }, alpha);
  }

  private clampedProgressPercent(): number {
    return Math.round(Math.max(0, Math.min(1, this.progress)) * 100);
  }

  private episodeOverlayX(): number {
    return this.cardWidth - (isTvMetrics() ? tv(36) : 26.7);
  }

  private episodeOverlayY(): number {
    return this.cardHeight - (isTvMetrics() ? tv(33) : 26.3);
  }

  build() {

    Column({ space: this.episodeCaption.length > 0 ? 0 : Spacing.xs }) {
      Stack() {
      if (this.stackCount > 1) {
        Column()
          .width(Math.max(0, this.cardWidth - (isTvMetrics() ? tv(16) : 16)))
          .height(this.cardHeight)
          .borderRadius(this.resolvedArtworkRadius())
          .backgroundColor(toResourceColorWithAlpha(activeColors().surfaceSoft, 0.55))
          .border({ width: 1, color: toResourceColor(activeColors().line) })
          .translate({ y: isTvMetrics() ? -tv(6) : -6 })
          .hitTestBehavior(HitTestMode.None)
        Column()
          .width(Math.max(0, this.cardWidth - (isTvMetrics() ? tv(8) : 8)))
          .height(this.cardHeight)
          .borderRadius(this.resolvedArtworkRadius())
          .backgroundColor(toResourceColorWithAlpha(activeColors().surfaceSoft, 0.8))
          .border({ width: 1, color: toResourceColor(activeColors().line) })
          .translate({ y: isTvMetrics() ? -tv(3) : -3 })
          .hitTestBehavior(HitTestMode.None)
      }
      if (!isTvMetrics()) {
        Column()
          .width(this.cardWidth)
          .height(this.cardHeight)
          .borderRadius(this.resolvedArtworkRadius())
          .backgroundColor(toResourceColor(activeColors().surfaceSoft))
          .scale({ x: this.artworkScale(), y: this.artworkScale() })
          .shadow(this.secondShadowLayer())
        // Web's 20 vp ring glow. ArkUI draws no shadow for a transparent box, so like the layer above this is an opaque underlay behind the art.
        Column()
          .width(this.cardWidth)
          .height(this.cardHeight)
          .borderRadius(this.resolvedArtworkRadius())
          .backgroundColor(toResourceColor(activeColors().surfaceSoft))
          .opacity(this.visualFocus())
          .scale({ x: this.artworkScale(), y: this.artworkScale() })
          .shadow({ radius: 20, color: this.focusRingColor(0.45), offsetY: 0 })
          .hitTestBehavior(HitTestMode.None)
      }
      Stack({ alignContent: Alignment.Bottom }) {
        if (this.artwork !== undefined) {
          Image(this.artwork)
            .attributeModifier(new NonEmptyComponentIdModifier(this.imageMeasurementId))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .draggable(false)
            .onAreaChange((_oldArea: Area, _area: Area) => { this.onArtworkAreaChanged(); })
        } else {
          Skeleton({ blockWidth: this.cardWidth, blockHeight: this.cardHeight, radius: this.resolvedArtworkRadius() })
        }

        if (this.artWash > 0 && this.artwork !== undefined) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(`rgba(30, 30, 30, ${this.artWash})`)
            .hitTestBehavior(HitTestMode.None)
        }

        if (this.progress >= 0) {
          Row() {
            Row()
              .width(`${this.clampedProgressPercent()}%`)
              .height('100%')
              .backgroundColor(toResourceColor(BRAND_PINK))
          }
          .width('100%')
          .height(PROGRESS_BAR_HEIGHT)
          .accessibilityRole(AccessibilityRoleType.IMAGE) // web: the track is an image-role box with the fill inside
          .backgroundColor(isTvMetrics() ? toResourceColor(activeColors().line) : 'rgba(255, 255, 255, 0.2)') // web phone: a white 20% track in both themes
          .justifyContent(FlexAlign.Start)
        }

        if (this.unseen && this.stackCount <= 1) {
          Column()
            .width(this.dotSize())
            .height(this.dotSize())
            .borderRadius(this.dotSize() / 2)
            .accessibilityRole(AccessibilityRoleType.IMAGE)
            .backgroundColor(toResourceColor(BRAND_PINK))
            .border({ width: 2, color: 'rgba(255, 255, 255, 0.94)' })
            .shadow({ radius: tv(9), color: 'rgba(31, 14, 20, 0.45)', offsetY: tv(2) })
            .position({ x: this.cardWidth - this.dotSize() - this.dotInset(), y: this.dotInset() })
        }
        if (this.stackCount > 1 && this.stackBadgeLabel.length > 0) {
          Text(this.stackBadgeLabel)
            .fontFamily(nunito(700))
            .fontSize(isTvMetrics() ? tv(11) : 10)
            .fontColor('#ffffff')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(Radii.pillFull)
            .backgroundColor('rgba(16, 12, 16, 0.86)')
            .border({ width: 1, color: 'rgba(255, 255, 255, 0.22)' })
            .position({ x: this.dotInset(), y: this.dotInset() })
        }
        if (this.episodeNumberOverlay.length > 0) {
          Text(this.episodeNumberOverlay).fontFamily(nunitoAt(560, isTvMetrics() ? tv(19.2) : 13))
            .width(isTvMetrics() ? tv(24) : 16)
            .fontSize(isTvMetrics() ? tv(19.2) : 13).translate({ y: (isTvMetrics() ? -3.12 : 0) }).lineHeight(webLineHeight(isTvMetrics() ? tv(19.2) : 13)).halfLeading(true)
            .fontWeight(600)
            .fontColor('#ffffff')
            .textAlign(TextAlign.End)
            .maxLines(1)
            .shadow({ radius: tv(4), color: 'rgba(0, 0, 0, 0.75)', offsetY: tv(1) })
            .position({ x: this.episodeOverlayX(), y: this.episodeOverlayY() })
        }
      }
      .width(this.cardWidth)
      .height(this.cardHeight)
      .clip(true)
      .borderRadius(this.resolvedArtworkRadius())
      .backgroundColor(toResourceColor(activeColors().surfaceSoft)) // web: the art frame paints the soft surface behind the image
      .scale({ x: this.artworkScale(), y: this.artworkScale() })
      .shadow(this.shadowLayer())
      .outline({ width: tv(FOCUS_RING_WIDTH), color: this.focusRingColor(this.visualFocus()), radius: this.resolvedArtworkRadius() + tv(FOCUS_RING_WIDTH) })
      // Web's 3 vp outer ring and 20 vp glow (45%): the outline stays outside the art without shifting layout.
      if (isTvMetrics()) {
        Column()
          .width(this.cardWidth)
          .height(this.cardHeight)
          .borderRadius(this.resolvedArtworkRadius())
          .opacity(this.visualFocus())
          .scale({ x: this.artworkScale(), y: this.artworkScale() })
          .shadow({ radius: 20, color: this.focusRingColor(0.45), offsetY: 0 })
          .hitTestBehavior(HitTestMode.None)
      }
      }
      .width(this.cardWidth)
      .height(this.cardHeight)

      if (this.episodeCaption.length > 0) {
        // two text elements as web has them (the caption, then the title on the same baseline)
        Row({ space: tv(SERIES_EPISODE_CAPTION_TITLE_GAP) - (isTvMetrics() && this.episodeCaption.length > 6 ? 1.15 : 0) }) { // a long TV caption box snaps 1.15 wider than its run (web: title starts 8.8 after the run)
          Text(this.episodeCaption).fontFamily(nunitoAt(700, this.subtitleFontSize))
            .fontSize(this.subtitleFontSize).letterSpacing((isTvMetrics() ? -0.212 : 0)).lineHeight(webLineHeight(this.subtitleFontSize)).halfLeading(true)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.artWash > 0 ? '#ffffff' : ((this.focusedCaption || (isTvMetrics() && this.visualFocus() > 0.5)) ? (resolvedThemeMode() === 'dark' ? '#ffffff' : '#000000') : toResourceColor(activeColors().inkMuted)))
            .maxLines(1)
            .translate({ y: -1 })
          Text(this.title).fontFamily(nunitoAt(this.softCaption || !isTvMetrics() ? 610 : CARD_TITLE_FONT_WEIGHT, this.titleFontSize)) // phone: web's episode title is not bold
            .fontSize(this.titleFontSize).lineHeight(webLineHeight(this.titleFontSize)).halfLeading(true)
            .fontWeight(this.softCaption || !isTvMetrics() ? FontWeight.Medium : CARD_TITLE_FONT_WEIGHT)
            .fontColor(this.artWash > 0 ? '#ffffff' : ((this.focusedCaption || (isTvMetrics() && this.visualFocus() > 0.5)) ? (resolvedThemeMode() === 'dark' ? '#ffffff' : '#000000') : toResourceColor(this.softCaption ? activeColors().inkSoft : activeColors().ink)))
            .letterSpacing((tv(this.titleFontSize * -0.015)) + (isTvMetrics() ? -0.326 : 0))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width(this.cardWidth)
        .alignItems(VerticalAlign.Bottom)
        .padding({ top: tv(SERIES_EPISODE_CAPTION_TOP_PADDING) + (isTvMetrics() ? (this.artWash > 0 ? 0.6 : 0) : 2.4) })
        .margin({ bottom: isTvMetrics() ? (this.artWash > 0 ? 1.4 : 1.75) : 0 }) // web: the episode and chapter links are 28.8 under the art, text centre unchanged
      } else {
        Text(this.title).fontFamily(nunitoAt(this.softCaption ? 610 : CARD_TITLE_FONT_WEIGHT, this.titleFontSize))
          .width(this.cardWidth)
          .fontSize(this.titleFontSize).lineHeight(webLineHeight(this.titleFontSize)).halfLeading(true)
          .fontWeight(this.softCaption ? 610 : CARD_TITLE_FONT_WEIGHT)
          .letterSpacing(this.titleFontSize * -0.0154 + (isTvMetrics() ? -0.12 : 0.06)) // web's caption tracking (fitted to the layout refs' run widths, TV and phone)
          .fontColor((this.focusedCaption || (isTvMetrics() && this.visualFocus() > 0.5)) ? (resolvedThemeMode() === 'dark' ? '#ffffff' : '#000000') : toResourceColor(activeColors().ink))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          // web phone caption: 9 vp lower than the TV one and 2.3 vp in from the card edge
          .padding(this.softCaption ? { top: 7.3, left: 2.3 } : { top: tv(TV_CAPTION_TOP_GAP), left: tv(TV_CAPTION_INSET) })
          .margin({ bottom: this.subtitle.length > 0 ? 0 : (this.softCaption ? 2.1 : (this.variant === 'grid' ? 1.8 : 0)) }) // web: the link box ends 3.3 (phone) or 3.4 (TV grid) under a title-only caption
      }

      if (this.subtitle.length > 0 && this.episodeCaption.length === 0) {
        Text(this.subtitle).fontFamily(nunitoAt(400, this.subtitleFontSize))
          .width(this.cardWidth)
          .fontSize(this.subtitleFontSize).lineHeight(webLineHeight(this.subtitleFontSize)).halfLeading(true)
          .fontWeight(FontWeight.Normal)
          .fontColor((this.focusedCaption || (isTvMetrics() && this.visualFocus() > 0.5)) ? (resolvedThemeMode() === 'dark' ? '#ffffff' : '#000000') : toResourceColor(this.softCaption || isTvMetrics() ? activeColors().inkMuted : activeColors().ink))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .letterSpacing(isTvMetrics() ? -0.2 : -0.11) // web's subtitle run is narrower than ArkUI lays it out
          .padding(this.softCaption ? { left: 2.3, top: 0.5 } : { left: tv(TV_CAPTION_INSET), top: 0.5 })
          .margin({ bottom: this.variant === 'home' ? (isTvMetrics() ? -14.2 : -11.49) : 0 }) // web Home: the card link ends above the subtitle line (phone: art + 24.68 = 113.56 vp)
      }
    }
    .width(this.cardWidth)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(this.linkRadius) // web: the card link's own radius (no clip; the art keeps its own)
    .scale({ x: this.cardScale(), y: this.cardScale() })
    .translate({ y: this.cardTranslateY() })
    .accessibilityText(this.linkName())
    .accessibilityRole(AccessibilityRoleType.HYPERLINK)
    .accessibilityGroup(true)
    .focusable(true)
    .onFocus(() => {
      this.setFocused(true);
      this.onFocused();
    })
    .onBlur(() => {
      this.setFocused(false);
    })
    .onClick(() => {
      if (this.longPressFired) {
        this.longPressFired = false;
        return;
      }
      this.onSelect();
    })
    .gesture(
      LongPressGesture({ repeat: false }).onAction(() => {
        this.longPressFired = true;
        this.onLongPress();
      })
    )
  }
}
