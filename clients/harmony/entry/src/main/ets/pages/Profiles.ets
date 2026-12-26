/**
 * "Who's watching" profile picker (brief section 4.7 "Profiles", section
 * 5.11 "Avatar presets", and section 9 Slice 5's Profiles acceptance
 * criteria).
 *
 * Loads `data/ProfileRepository.ets#listProfiles()` (server route: GET
 * users/profiles, see that file's own header comment for the exact path)
 * and renders its `AvailableProfileResponse[]` as a grid of
 * `design/components/ProfileAvatar.ets` tiles, one per profile, using
 * `core/AvatarPreset.ts`'s `resolveAvatarPreset(userId)` to pick each
 * tile's deterministic gradient preset id (brief 5.11: this page resolves
 * the preset, `ProfileAvatar.ets` never hashes a user id itself). Under
 * `AuthMode::FullAccount` the repository degrades to a single-entry list
 * (brief 4.7); this page renders that as one tile rather than treating a
 * short list as an error or an empty state, per this slice's own
 * acceptance criteria.
 *
 * A tapped/selected profile whose `pin_locked` is true opens a numeric PIN
 * prompt that calls `data/ProfileRepository.ets#verifyPin(...)`; a profile
 * with `pin_locked === false` skips straight to selection. Per brief 4.7,
 * `verify-pin` only unlocks the target profile, it is not itself a profile
 * switch (a real switch needs "a separately stored per-profile session, or
 * a fresh pairing for that profile", left undocumented beyond that one
 * sentence) -- this page's job ends at replacing the nav stack with
 * `ROUTES.Home` once the PIN (if any) is verified, exactly per this
 * slice's acceptance criteria; it does not invent a profile-switch
 * endpoint the brief never specifies.
 *
 * Sign-out calls `getSessionManager().signOut()` (via `AppContainer.ets`,
 * the one approved way a page reaches session state, per this project's
 * layering rule that `pages/` may never import `auth/` or `net/` directly)
 * then replaces the nav stack with `ROUTES.Pairing` (a server address is
 * still configured; `SessionManager.ets#signOut`'s own contract preserves
 * the server address list) or, defensively, `ROUTES.ServerSetup` if
 * `ServerDirectory` reports no active server at all.
 *
 * The TV "Sign in / Add another profile" tile opens the QR sign-in (`ROUTES.Pairing`), as web's TV does; a successful
 * link replaces the route with the picker. Profiles themselves are managed on Playarr Server.
 *
 * Wired into `profile/router_map.json` as the `Profiles` route (name ->
 * `pages/Profiles.ets` -> `ProfilesBuilder`, below), matching
 * `navigation/Routes.ets`'s now-exported `ROUTE_PROFILES` -- the same
 * pattern `pages/ServerSetup.ets` and `pages/Pairing.ets` already
 * established for their own routes in this same slice.
 */

import { nunito, nunitoAt, arrowFont, webLineHeight } from '../design/Typography';
import type { AvailableProfileResponse } from '../core/Types/Profiles.ts';
import { resolveAvatarPreset } from '../core/AvatarPreset.ts';
import { BRAND_PINK, BRAND_PINK_SOFT, Spacing, Radii } from '../core/Tokens';
import type { RgbaColor } from '../core/Tokens';

import { listProfiles, verifyPin, syncCurrentAvatar } from '../data/ProfileRepository';

import { getSessionManager, getServerDirectory, saveThemeChoice, savedLanguageChoice, saveLanguageChoice, deviceLanguageTag } from '../AppContainer';
import { t, LANGUAGE_NAMES, SUPPORTED_LANGUAGES, resolveLanguage, setCurrentLanguage } from '../core/Language';
import { getNavStack, pushRoute, replaceRoute } from '../navigation/NavStack';
import { ROUTES } from '../navigation/Routes';

import { SelectField, themeChoices } from '../design/components/SelectField';
import type { Choice } from '../design/components/ChoiceSegments';
import { openInBrowser } from '../util/ExternalLink';
import { activeColors, resolvedThemeMode, setThemeModeSetting, tintFilter, toResourceColor, toResourceColorWithAlpha } from '../design/Theme';
import type { ThemeModeSetting } from '../design/Theme';
import { isTvMetrics, tv, TvGeometry } from '../design/Metrics';
import { INTERACTION_CURVE, INTERACTION_CARD_MS } from '../design/Motion';
import { FOCUS_LIFT, effectiveFocusPercent, DEFAULT_ACTIVE_RAIL_FACTOR } from '../design/components/FocusLift';
import { AsyncState, AsyncStateKind } from '../design/components/AsyncState';
import { ProfileAvatar } from '../design/components/ProfileAvatar';
import { PlayarrLogo } from '../design/components/PlayarrLogo';

// Layout/typography literals with no matching `core/Tokens.ts` field (that
// file has no typography table at all, per `design/components/
// FeatureCopy.ets`'s own header comment) -- named constants here rather
// than inline magic numbers, the same documented-exception pattern every
// other `design/`/`pages/` file in this client already follows.
const HEADING_FONT_SIZE: number = 28;
const PIN_TITLE_FONT_SIZE: number = 20;
const SUBHEADING_FONT_SIZE: number = 15;
const PROFILE_NAME_FONT_SIZE: number = 16;
// Web `.profile-action-button` gear: 44 px round, 18 px pink icon.
const SETTINGS_BUTTON_SIZE: number = 44;
const SETTINGS_ICON_SIZE: number = 18;
const PROFILE_STATUS_FONT_SIZE: number = 12;
const ADD_PROFILE_GLYPH_FONT_SIZE: number = 32;

// Avatar sizing: a "who's watching" picker tile is deliberately larger than
// `ProfileAvatar.ets`'s own 64vp default (sized for a nav-rail account
// tile, per that file's own header comment) -- scaled through
// `design/Metrics.ets#tv()` on the TV profile the same way every other
// TV-geometry literal in this client is, and used as-is on the touch
// profile.
const TV_AVATAR_DIAMETER: number = 168;
// Web TV picker geometry (live DOM, 1920x1080).
const TV_CHOICES_TOP: number = 382;
const TV_CHOICE_WIDTH: number = 244;
const TV_CHOICE_GAP: number = 42;
const TV_ACTION_HEIGHT: number = 44;
const TV_ACTION_ICON: number = 18;
const TV_ACTION_TEXT: number = 10.752;
// Web foot-of-page pills at y=1002: Check for updates from x=48, Clients ending at x=1866.
const FOOTER_TOP: number = 1002;
const FOOTER_LEFT: number = 48;
const FOOTER_RIGHT_LEFT: number = 1752;
const CLIENTS_URL: string = 'https://playarr.app/clients';
// Web `.theme-select` on the profile picker: 144 wide at (1551, 50).
const THEME_SELECT_LEFT: number = 1551;
const THEME_SELECT_TOP: number = 50;
const THEME_SELECT_WIDTH: number = 144;
const LANGUAGE_SELECT_WIDTH: number = 168;
const TV_ADD_START: string = '#3d202a';
const TV_ADD_END: string = '#a82655';
// Light theme: the add tile's gradient is the pale mix web draws, and the kicker is web's `--brand-ink`.
const LIGHT_ADD_START: string = '#f3ccd6';
const LIGHT_ADD_END: string = '#b83f60';
const BRAND_INK_LIGHT: RgbaColor = { r: 130, g: 30, b: 54, a: 1 };
const TOUCH_AVATAR_DIAMETER: number = 104;
// Web phone profile picker (360 vp reference): 144 vp avatars 23 apart from x=25, the heading block from x=32.5, the selects at the top right.
const PHONE_CHOICE_WIDTH: number = 144;
const PHONE_CHOICE_GAP: number = 18.76;
const PHONE_CHOICES_LEFT: number = 21.76;
const PHONE_HEADING_LEFT: number = 32.2;
const PHONE_HEADING_SIZE: number = 39.6; // web dump
const PHONE_KICKER_TOP: number = 68;
const PHONE_CHOICES_TOP: number = 49.75; // 64.3 less the 8.7 the heading moved down
const PHONE_SELECT_HEIGHT: number = 48;
const PHONE_SELECT_FONT: number = 11.7;
const PHONE_SELECT_RADIUS: number = 0;
const PHONE_SELECT_WIDTH: number = 112.5;
const PHONE_SELECT_TOP: number = 14;
const PHONE_SELECT_RIGHT: number = 14;
const PHONE_FOOTER_RIGHT: number = 22;
const PHONE_FOOTER_BOTTOM: number = 23;
const PIN_DIALOG_AVATAR_DIAMETER: number = 72;

const TILE_MARGIN: number = Spacing.md;
const PIN_LENGTH: number = 4;
const PIN_DIALOG_WIDTH: number = 320;
const PIN_INPUT_WIDTH: number = 180;

// Modal scrim: a plain translucent black, not a theme-dependent
// `core/Tokens.ts` colour role (there is no "modal backdrop" role, and
// `activeColors().ink` would render near-white in dark mode, exactly
// wrong for a dimming backdrop) -- the same documented exception
// `design/components/ProfileAvatar.ets`'s own rgba(255,255,255,*)
// highlight and `design/components/Skeleton.ets`'s shimmer already
// establish for a colour with no matching token.
const MODAL_SCRIM_ALPHA: number = 0.55;

enum ProfilesViewState {
  Loading,
  Error,
  Ready,
}

@Component
struct Profiles {
  // Tracked purely to force a re-render when the theme changes; the actual
  // colour decision always goes through design/Theme.ets's own resolver
  // functions (see that file's header comment for this pattern, already
  // used by every design/ component in this client).
  @StorageProp('colorMode') private sysColorMode: ColorMode = ColorMode.LIGHT;
  @StorageProp('themeModeSetting') private themeSetting: ThemeModeSetting = 'system';

  /** Web's update note under the Check for updates pill; '' before it is tapped. */
  @State private languageChoice: string = 'system';
  @State private updateNote: string = '';
  @State private viewState: ProfilesViewState = ProfilesViewState.Loading;
  @State private profiles: AvailableProfileResponse[] = [];
  @State private errorMessage: string = '';

  @State private pinTargetProfile: AvailableProfileResponse | null = null;
  @State private sessionPinUnlock: boolean = false;
  @State private pinValue: string = '';
  @State private pinError: string = '';
  @State private pinSubmitting: boolean = false;

  @State private signOutFocusPercent: number = 0;
  @State private pinCancelFocusPercent: number = 0;
  @State private pinContinueFocusPercent: number = 0;

  /** The avatar chosen in Settings > Profile avatar ('' until one is saved on the server). */
  @StorageProp('currentAvatarPreset') private avatarOverride: string = '';

  private signingOut: boolean = false;

  aboutToAppear(): void {
    savedLanguageChoice().then((value: string) => { this.languageChoice = value; });
    syncCurrentAvatar();
    this.loadProfiles();
  }

  /** `GET users/profiles` via `data/ProfileRepository.ets#listProfiles()`.
   * Never throws (`ApiResult` end to end) -- a failure is reflected as
   * `ProfilesViewState.Error` with a message, not an exception. */
  private async loadProfiles(): Promise<void> {
    this.viewState = ProfilesViewState.Loading;
    const result = await listProfiles();
    if (result.kind === 'ok') {
      this.profiles = result.value;
      // The nav rail's identity tile reads the signed-in profile from here.
      for (const profile of result.value) {
        if (profile.is_current) {
          AppStorage.setOrCreate<string>('currentProfileId', profile.id);
          AppStorage.setOrCreate<string>('currentProfileName', profile.display_name);
        }
      }
      this.viewState = ProfilesViewState.Ready;
      return;
    }
    if (getSessionManager().needsPinUnlock()) {
      this.sessionPinUnlock = true;
      this.pinTargetProfile = null;
      this.pinValue = '';
      this.pinError = '';
      this.viewState = ProfilesViewState.Ready;
      return;
    }
    if (result.kind === 'network_failure') {
      this.errorMessage = 'Could not reach the server. Check your connection and try again.';
    } else if (result.envelope.kind === 'general') {
      this.errorMessage = result.envelope.message;
    } else {
      this.errorMessage = 'Something went wrong loading profiles. Please try again.';
    }
    this.viewState = ProfilesViewState.Error;
  }

  /** Only the signed-in profile can open Home directly; switching to another
   * profile requires signing in as that account via QR pairing rather than
   * silently reusing the current account's session. */
  private selectProfile(profile: AvailableProfileResponse): void {
    if (!profile.is_current) {
      return;
    }
    if (profile.pin_locked) {
      this.pinTargetProfile = profile;
      this.pinValue = '';
      this.pinError = '';
      return;
    }
    this.completeProfileSelection();
  }

  /** Closes any open PIN prompt and replaces the nav stack with Home --
   * never pushes, per this slice's acceptance criteria ("Back from
   * Profiles does not return to Pairing"). See this file's header comment
   * for why this page's own responsibility ends here. */
  private completeProfileSelection(): void {
    this.pinTargetProfile = null;
    this.pinValue = '';
    this.pinError = '';
    replaceRoute(getNavStack(), ROUTES.Home);
  }

  private closePinPrompt(): void {
    this.pinTargetProfile = null;
    this.sessionPinUnlock = false;
    this.pinValue = '';
    this.pinError = '';
    this.pinSubmitting = false;
  }

  /** Submits either an idle session PIN unlock (`POST /api/v1/auth/unlock`)
   * or a profile PIN check (`POST /api/v1/users/profiles/{id}/verify-pin`). */
  private async submitPin(): Promise<void> {
    if (this.pinValue.length !== PIN_LENGTH || this.pinSubmitting) {
      return;
    }
    if (this.sessionPinUnlock) {
      this.pinSubmitting = true;
      this.pinError = '';
      const outcome = await getSessionManager().unlockWithPin(this.pinValue);
      this.pinSubmitting = false;
      if (outcome === 'ok') {
        this.closePinPrompt();
        await this.loadProfiles();
        return;
      }
      if (outcome === 'pin_locked') {
        this.pinError = 'Too many incorrect PIN attempts. Wait a moment and try again.';
        return;
      }
      if (outcome === 'unauthorized') {
        this.closePinPrompt();
        replaceRoute(getNavStack(), ROUTES.Pairing);
        return;
      }
      if (outcome === 'network_failure') {
        this.pinError = 'Could not reach the server. Check your connection and try again.';
        return;
      }
      this.pinError = 'Incorrect PIN. Try again.';
      return;
    }
    const target = this.pinTargetProfile;
    if (target === null) {
      return;
    }
    this.pinSubmitting = true;
    this.pinError = '';
    const result = await verifyPin(target.id, this.pinValue);
    this.pinSubmitting = false;
    if (result.kind === 'ok') {
      if (result.value.verified) {
        this.completeProfileSelection();
        return;
      }
      this.pinError = 'Incorrect PIN. Try again.';
      return;
    }
    if (result.kind === 'network_failure') {
      this.pinError = 'Could not reach the server. Check your connection and try again.';
      return;
    }
    this.pinError = 'Incorrect PIN. Try again.';
  }

  /** Strips non-digit characters and clamps to `PIN_LENGTH`, so the field
   * only ever holds a plain numeric string regardless of what the on
   * screen keyboard reports. */
  private onPinDigitsChange(rawValue: string): void {
    let digitsOnly = '';
    for (const character of rawValue) {
      if (character >= '0' && character <= '9') {
        digitsOnly = digitsOnly + character;
      }
    }
    if (digitsOnly.length > PIN_LENGTH) {
      digitsOnly = digitsOnly.slice(0, PIN_LENGTH);
    }
    this.pinValue = digitsOnly;
    this.pinError = '';
  }

  /** Sign-out (brief section 9 Slice 3's sign-out contract, consumed here
   * through `AppContainer.ets` only): clears tokens via
   * `getSessionManager().signOut()`, then routes to `ROUTES.Pairing` when a
   * server address is still configured (the normal case -- sign-out
   * preserves the server address list) or, defensively, `ROUTES.ServerSetup`
   * when `ServerDirectory` reports none at all. */
  private async handleSignOut(): Promise<void> {
    if (this.signingOut) {
      return;
    }
    // signOut() first waits, for a few seconds at most, for the minimised player's last progress save (`SessionManager#setBeforeSessionChange`).
    this.signingOut = true;
    try {
      await getSessionManager().signOut();
    } finally {
      this.signingOut = false;
    }
    const activeBaseUrl = getServerDirectory().getActiveBaseUrl();
    if (activeBaseUrl === null) {
      replaceRoute(getNavStack(), ROUTES.ServerSetup);
      return;
    }
    replaceRoute(getNavStack(), ROUTES.Pairing);
  }

  private setSignOutFocused(focused: boolean): void {
    this.getUIContext().animateTo({ duration: INTERACTION_CARD_MS, curve: INTERACTION_CURVE }, () => {
      this.signOutFocusPercent = focused ? 1 : 0;
    });
  }

  private setPinCancelFocused(focused: boolean): void {
    this.getUIContext().animateTo({ duration: INTERACTION_CARD_MS, curve: INTERACTION_CURVE }, () => {
      this.pinCancelFocusPercent = focused ? 1 : 0;
    });
  }

  private setPinContinueFocused(focused: boolean): void {
    this.getUIContext().animateTo({ duration: INTERACTION_CARD_MS, curve: INTERACTION_CURVE }, () => {
      this.pinContinueFocusPercent = focused ? 1 : 0;
    });
  }

  private choiceLabel(choices: Choice[], value: string): string {
    const found = choices.find((choice: Choice) => choice.value === value);
    return found !== undefined ? found.label : '';
  }

  private languageChoices(): Choice[] {
    const choices: Choice[] = [{ value: 'system', label: t('settings.language.optionSystem', 'Auto') }];
    for (const language of SUPPORTED_LANGUAGES) {
      choices.push({ value: language, label: LANGUAGE_NAMES[language] });
    }
    return choices;
  }

  private statusLabel(profile: AvailableProfileResponse): string {
    if (profile.is_current) {
      return t('pages.profiles.statusCurrent', 'Watching now');
    }
    return t('pages.profiles.statusSignInToSwitch', 'Sign in to switch');
  }

  /** Web's foot-of-page pills (Check for updates, Clients): a 44 px pill on surface-strong at 0.64, text only. */
  @Builder
  private footerPill(label: string, x: number, y: number, onTap: () => void, phone: boolean = false): void {
    if (phone) {
      // web: a pill whose link text and arrow are two elements ("Clients", "→")
      Row({ space: 8.8 }) {
        Text('Clients').fontFamily(nunitoAt(720, 7.68)).fontSize(7.68).lineHeight(webLineHeight(7.68)).halfLeading(true).fontWeight(FontWeight.Bold)
          .fontColor(toResourceColor(activeColors().inkSoft))
        Text('→').fontFamily(arrowFont(720)).fontSize(7.68).lineHeight(webLineHeight(7.68)).halfLeading(true).fontWeight(FontWeight.Normal)
          .fontColor(toResourceColor(activeColors().inkSoft))
      }
      .height(tv(TV_ACTION_HEIGHT))
      .accessibilityText('Clients').accessibilityRole(AccessibilityRoleType.HYPERLINK).accessibilityGroup(true)
      .padding({ left: 15.78, right: 15.78 }) // web's pill is 75.55 wide: 1 + 15.78 + the two runs + 8.8 gap
      .borderRadius(tv(TV_ACTION_HEIGHT / 2))
      .backgroundColor(toResourceColorWithAlpha(activeColors().surfaceStrong, 0.64))
      .border({ width: 1, color: toResourceColorWithAlpha(activeColors().ink, 0.16) })
      .position({ x: 262.5, y: '100%' })
      .markAnchor({ x: 0, y: PHONE_FOOTER_BOTTOM + TV_ACTION_HEIGHT })
      .focusable(true)
      .onClick(onTap)
    } else {
      Text(label).fontFamily(nunitoAt(700, tv(TV_ACTION_TEXT)))
        .fontSize(tv(TV_ACTION_TEXT)).letterSpacing((isTvMetrics() ? -0.161 : 0)).lineHeight(webLineHeight(tv(TV_ACTION_TEXT))).halfLeading(true)
        .fontWeight(FontWeight.Bold)
        .fontColor(toResourceColor(activeColors().inkSoft))
        .height(tv(TV_ACTION_HEIGHT))
        .padding({ left: tv(17), right: tv(17) })
        .accessibilityText(label).accessibilityRole(AccessibilityRoleType.BUTTON).accessibilityGroup(true)
        .borderRadius(tv(TV_ACTION_HEIGHT / 2))
        .backgroundColor(toResourceColorWithAlpha(activeColors().surfaceStrong, 0.64))
        .border({ width: 1, color: toResourceColorWithAlpha(activeColors().ink, 0.16) })
        .position({ x: tv(x), y: tv(y) })
        .focusable(true)
        .onClick(onTap)
    }
  }

  /** Web `.profile-action-button`: a 44 px pill on surface-strong at 0.64. */
  @Builder
  private tvActionButton(icon: Resource, label: string, tint: RgbaColor, onTap: () => void): void {
    Row({ space: tv(8) }) {
      Image(icon)
        .width(tv(TV_ACTION_ICON))
        .height(tv(TV_ACTION_ICON))
        .colorFilter(tintFilter(tint))
      if (label.length > 0) {
        Text(label).fontFamily(nunitoAt(isTvMetrics() ? 700 : 720, isTvMetrics() ? tv(TV_ACTION_TEXT) : 7.68))
          .fontSize(isTvMetrics() ? tv(TV_ACTION_TEXT) : 7.68).letterSpacing(((isTvMetrics() ? -0.107 : 0)) + (!isTvMetrics() ? -0.08 : 0)).lineHeight(webLineHeight(isTvMetrics() ? tv(TV_ACTION_TEXT) : 7.68)).halfLeading(true)
          .fontWeight(FontWeight.Bold)
          .fontColor(toResourceColor(activeColors().inkSoft))
      }
    }
    .height(tv(TV_ACTION_HEIGHT))
    .constraintSize({ minWidth: tv(TV_ACTION_HEIGHT) })
    .justifyContent(FlexAlign.Center)
    .padding({ left: label.length > 0 ? tv(isTvMetrics() ? 15 : 15.57) : 0, right: label.length > 0 ? tv(isTvMetrics() ? 15 : 15.57) : 0 })
    .accessibilityText((label.length > 0 ? label + ' ' + this.currentName() : this.currentName() + ' settings')).accessibilityRole(AccessibilityRoleType.BUTTON).accessibilityGroup(true)
    .borderRadius(tv(TV_ACTION_HEIGHT / 2))
    .backgroundColor(toResourceColorWithAlpha(activeColors().surfaceStrong, 0.64))
    .border({ width: 1, color: toResourceColorWithAlpha(activeColors().ink, 0.16) })
    .focusable(true)
    .onClick(onTap)
  }

  /** Web TV profile picker (`pages/Profiles.tsx` at 1920x1080): the pink "Profiles" kicker, an 80.64 px
   * "Who's watching?", 244 px avatars 42 px apart from y=382 with name and status, the current profile's
   * settings and sign-out actions, and the add tile with a dashed ring. */
  @Builder
  private tvPicker(): void {
    Stack({ alignContent: Alignment.Top }) {
      PlayarrLogo({ logoSize: this.pick(TvGeometry.logoSize, 30) })
        .position({ x: this.pick(TvGeometry.logoLeft, 21), y: this.pick(TvGeometry.logoTop, 20) })
      // Web's foot-of-page pills: Check for updates (bottom left) and the Clients link (bottom right). HarmonyOS has
      // no in-app installer, so the update check says what web says for a build that cannot update itself.
      if (isTvMetrics()) {
        this.footerPill(this.updateNote.length > 0 ? t('pages.profiles.updateRetry', 'Try update again') : t('pages.profiles.checkForUpdates', 'Check for updates'), FOOTER_LEFT, FOOTER_TOP, (): void => {
          this.updateNote = t('pages.profiles.updateUnavailable', 'This Playarr build cannot start native updates.');
        })
      }
      if (this.updateNote.length > 0 && isTvMetrics()) {
        Text(this.updateNote).fontFamily(nunitoAt(400, tv(13.4)))
          .fontSize(tv(13.4)).lineHeight(webLineHeight(tv(13.4))).halfLeading(true)
          .fontColor(toResourceColor(activeColors().inkSoft))
          .position({ x: tv(FOOTER_LEFT), y: tv(FOOTER_TOP - 28) })
      }
      // Web's TV profile picker has no Clients pill (the 2026-10-18 reference shows only Check for updates).
      if (!isTvMetrics()) {
        this.footerPill('Clients →', FOOTER_RIGHT_LEFT, FOOTER_TOP, (): void => {
          openInBrowser(getContext(this), CLIENTS_URL);
        }, true)
      }
      // Web's top-right controls: the theme select and the language select (Auto, English, Thai, Japanese).
      Row({ space: this.pick(14, 8) }) {
        SelectField({
          options: themeChoices(),
          lead: 'sun',
          controlName: 'x',
          controlPrefix: 'Theme: ',
          labelWeight: 720,
          labelSize: PHONE_SELECT_FONT,
          value: this.themeSetting,
          selectWidth: isTvMetrics() ? THEME_SELECT_WIDTH : PHONE_SELECT_WIDTH,
          minHeight: PHONE_SELECT_HEIGHT,
          radius: PHONE_SELECT_RADIUS,
          onChange: (value: string): void => {
            setThemeModeSetting(value as ThemeModeSetting);
            saveThemeChoice(value as ThemeModeSetting);
          },
        })
        SelectField({
          options: this.languageChoices(),
          lead: 'globe',
          controlName: 'x',
          labelWeight: 720,
          labelSize: PHONE_SELECT_FONT,
          value: this.languageChoice,
          selectWidth: isTvMetrics() ? LANGUAGE_SELECT_WIDTH : PHONE_SELECT_WIDTH,
          minHeight: PHONE_SELECT_HEIGHT,
          radius: PHONE_SELECT_RADIUS,
          onChange: (value: string): void => {
            this.languageChoice = value;
            setCurrentLanguage(resolveLanguage(value, deviceLanguageTag()));
            void saveLanguageChoice(value);
            // Rebuild the page so every label reads in the new language at once.
            replaceRoute(getNavStack(), ROUTES.Profiles);
          },
        })
      }
        .position(isTvMetrics() ? { x: tv(THEME_SELECT_LEFT), y: 49.67 } : { x: '100%', y: PHONE_SELECT_TOP })
        .markAnchor(isTvMetrics() ? { x: 0, y: 0 } : { x: PHONE_SELECT_RIGHT + PHONE_SELECT_WIDTH * 2 + 8, y: 0 })
        .zIndex(2)
      Column() {
      Text(t('pages.profiles.title', 'Profiles')).fontFamily(nunitoAt(isTvMetrics() ? 900 : 820, isTvMetrics() ? tv(10.368) : 7.36))
        .fontSize(isTvMetrics() ? tv(10.368) : 7.36).lineHeight(webLineHeight(isTvMetrics() ? tv(10.368) : 7.36)).halfLeading(true)
        .fontWeight(FontWeight.Bolder)
        .letterSpacing((isTvMetrics() ? tv(1.72) : tv(1.348) * 0.705) + (isTvMetrics() ? -0.42 : 0))
        .textCase(TextCase.UpperCase)
        .fontColor(toResourceColor(resolvedThemeMode() === 'dark' ? BRAND_PINK_SOFT : BRAND_INK_LIGHT))
        .height(tv(16))
        .margin({ top: this.pick(161.6, PHONE_KICKER_TOP), left: isTvMetrics() ? 0.04 : 142.3 })
        .alignSelf(isTvMetrics() ? ItemAlign.Auto : ItemAlign.Start)
      Text(t('pages.profiles.heading', 'Who’s watching?')).fontFamily(nunitoAt(500, this.pick(80.64, PHONE_HEADING_SIZE)))
        
        .fontSize(this.pick(80.64, PHONE_HEADING_SIZE)).lineHeight(webLineHeight(this.pick(80.64, PHONE_HEADING_SIZE))).halfLeading(true)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(((this.pick(-5.15, -2.77)) + (isTvMetrics() ? -0.633 : 0)) + (!isTvMetrics() ? -0.08 : 0))
        .fontColor(toResourceColor(activeColors().ink))
        .height(this.pick(77, 37))
        .margin({ top: this.pick(-9, -0.75), bottom: this.pick(4.2, 0), left: isTvMetrics() ? -0.25 : PHONE_HEADING_LEFT }) // TV: the 110 vp line overflows its 77 vp frame; web's run starts 4.2 higher
        .alignSelf(isTvMetrics() ? ItemAlign.Auto : ItemAlign.Start)
      Row({ space: this.pick(36.74, PHONE_CHOICE_GAP) }) { // TV: the profile tile is 5.49 wider each side than its avatar
        ForEach(this.profiles, (profile: AvailableProfileResponse) => {
          Column() {
            ProfileAvatar({
              presetId: profile.is_current && this.avatarOverride !== '' ? this.avatarOverride : resolveAvatarPreset(profile.id),
              diameter: this.pick(TV_CHOICE_WIDTH, PHONE_CHOICE_WIDTH),
              illustrationRatio: isTvMetrics() ? 0.853 : 0.848,
              initialFocus: profile.is_current,
              ringOn: profile.is_current && !isTvMetrics(),
              lift: profile.is_current ? 1.0816 : 1,
              onSelect: () => {
                this.selectProfile(profile);
              },
            })
              // web phone: the current profile's avatar is lifted and enlarged (measured 1.13x, 8.6 vp up on the pinned reference)
              .translate({ y: 0 })
              // web phone: the current avatar throws a wide crimson glow (0.28 at the ring, 0.11 at 17 vp out on the static ref, light theme; none above it)
              .borderRadius(this.pick(0, PHONE_CHOICE_WIDTH / 2)) // the glow follows the circle, not the square box
              .shadow(profile.is_current && !isTvMetrics() ? { radius: 40, color: 'rgba(130, 40, 66, 0.56)', offsetY: 16 } : { radius: 0, color: 'rgba(0, 0, 0, 0)' })
            Text(profile.display_name).fontFamily(nunitoAt(this.pick(700, 680), this.pick(17.28, 13.12)))
              .fontSize(this.pick(17.28, 13.12)).lineHeight(webLineHeight(this.pick(17.28, 13.12))).halfLeading(true)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(((this.pick(0.35, 0.28)) + (isTvMetrics() ? -0.125 : 0)) + (!isTvMetrics() ? -0.114 : 0))
              .fontColor(toResourceColor(activeColors().ink))
              .margin({ top: this.pick(16.78, profile.is_current ? 13.28 : 10.8) })  // web phone: the lifted current avatar pulls its name up
            Text(this.statusLabel(profile)).fontFamily(nunitoAt(this.pick(700, 690), this.pick(9.408, 6.72)))
              .fontSize(this.pick(9.408, 6.72)).lineHeight(webLineHeight(this.pick(9.408, 6.72))).halfLeading(true)
              .fontWeight(FontWeight.Bold)
              .letterSpacing((this.pick(1.12, 0.67)) + (isTvMetrics() ? -0.228 : 0))
              .textCase(TextCase.UpperCase)
              .fontColor(toResourceColor(activeColors().inkMuted))
              .margin({ top: this.pick(13.3, profile.is_current ? 11.5 : 9.5) })
            if (profile.is_current) {
              Row({ space: this.pick(9, 8.8) }) {
                this.tvActionButton($r('app.media.nav_settings'), '', BRAND_PINK, () => {
                  pushRoute(getNavStack(), ROUTES.Settings);
                })
                this.tvActionButton($r('app.media.action_sign_out'), t('settings.account.signOut', 'Sign out'), activeColors().inkSoft, () => {
                  this.handleSignOut();
                })
              }
              .margin(isTvMetrics() ? { top: 23.74 - 1.3, bottom: -67.74 + 1.3 } : { top: tv(21) + 5.4 - 1.1, bottom: -72.52 }) // web: the actions sit under the profile button, outside its box
            }
          }
          .width(this.pick(254.98, 150.48))
          .padding({ top: this.pick(4.09, 3.25), bottom: this.pick(1.0, 5.5) })
          .accessibilityText(profile.display_name + (profile.is_current ? ', current profile' : '')).accessibilityRole(AccessibilityRoleType.BUTTON).accessibilityGroup(true)
          .opacity(profile.is_current ? 1 : 0.55)
          .enabled(profile.is_current)
          .clip(false)
        }, (profile: AvailableProfileResponse): string => profile.id)
        // Web on TV: the tile opens the QR sign-in (/login/qr); a successful link returns to the picker.
        Column() {
          // Web `.profile-add`: the avatar gradient from surface-strong mixed 16% with the brand to #a82655,
          // under the avatar's top-left highlight, with a dashed ring.
          Stack() {
            Column()
              .width('100%')
              .height('100%')
              .linearGradient({ angle: 145, colors: [[resolvedThemeMode() === 'dark' ? TV_ADD_START : LIGHT_ADD_START, 0], [resolvedThemeMode() === 'dark' ? TV_ADD_END : LIGHT_ADD_END, 1]] })
            Column()
              .width('100%')
              .height('100%')
              .radialGradient({
                center: ['34%', '26%'],
                radius: this.pick(TV_CHOICE_WIDTH, PHONE_CHOICE_WIDTH) * 0.27,
                colors: [['rgba(255, 255, 255, 0.28)', 0], ['rgba(255, 255, 255, 0)', 1]],
              })
            Text('+').fontFamily(nunitoAt(300, this.pick(76.8, 38.4)))
              .translate({ x: this.pick(-0.52, 0), y: this.pick(-1.21, -0.14) })
              .letterSpacing(this.pick(4.84, 2.43)) // web's '+' run is wider than ArkUI lays it out
              .fontSize(this.pick(76.8, 38.4)).lineHeight(webLineHeight(this.pick(76.8, 38.4))).halfLeading(true)
              .fontWeight(FontWeight.Lighter)
              .fontColor(toResourceColor(activeColors().inkSoft))
          }
          .width(this.pick(TV_CHOICE_WIDTH, PHONE_CHOICE_WIDTH))
          .height(this.pick(TV_CHOICE_WIDTH, PHONE_CHOICE_WIDTH))
          .borderRadius(this.pick(TV_CHOICE_WIDTH, PHONE_CHOICE_WIDTH) / 2)
          .clip(true)
          .border({ width: 1, style: BorderStyle.Dashed, color: toResourceColorWithAlpha(activeColors().ink, 0.15) })
          Text(t('pages.profiles.signIn', 'Sign in')).fontFamily(nunitoAt(this.pick(700, 680), this.pick(17.28, 13.12)))
            .fontSize(this.pick(17.28, 13.12)).letterSpacing(((isTvMetrics() ? -0.136 : 0)) + (!isTvMetrics() ? -0.109 : 0)).lineHeight(webLineHeight(this.pick(17.28, 13.12))).halfLeading(true)
            .fontWeight(FontWeight.Bold)
            .fontColor(toResourceColor(activeColors().inkSoft))
            .margin({ top: this.pick(10.85, 9.35) })
          Text(t('pages.profiles.addAnotherProfile', 'Add another profile')).fontFamily(nunitoAt(this.pick(700, 690), this.pick(9.408, 6.72)))
            .fontSize(this.pick(9.408, 6.72)).lineHeight(webLineHeight(this.pick(9.408, 6.72))).halfLeading(true)
            .fontWeight(FontWeight.Bold)
            .letterSpacing((this.pick(0.66, 0.33)) + (isTvMetrics() ? -0.223 : 0))
            .textCase(TextCase.UpperCase)
            .textAlign(TextAlign.Center)
            .fontColor(toResourceColor(activeColors().inkMuted))
            .margin({ top: this.pick(10.62, 10.48), bottom: this.pick(1.7, 1.4) })
        }
        .width(this.pick(TV_CHOICE_WIDTH, PHONE_CHOICE_WIDTH))
        .margin({ top: this.pick(14.79, 12.33), right: this.pick(5.49, 0) })
        .accessibilityText(t('pages.profiles.signIn', 'Sign in') + ' ' + t('pages.profiles.addAnotherProfile', 'Add another profile')).accessibilityRole(AccessibilityRoleType.BUTTON).accessibilityGroup(true)
        .focusable(true)
        .onClick(() => {
          pushRoute(getNavStack(), ROUTES.Pairing);
        })
      }
      .alignItems(VerticalAlign.Top)
      .margin({ top: this.pick(TV_CHOICES_TOP - 242 - 19.25 - 0.68, PHONE_CHOICES_TOP), left: isTvMetrics() ? 0 : PHONE_CHOICES_LEFT })
      .alignSelf(isTvMetrics() ? ItemAlign.Auto : ItemAlign.Start)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
  }

  private currentName(): string {
    for (const profile of this.profiles) {
      if (profile.is_current) {
        return profile.display_name;
      }
    }
    return '';
  }

  /** A TV size scaled to the window, or the phone's own size (web phone profile picker). */
  private pick(tvSize: number, phoneSize: number): number {
    return isTvMetrics() ? tv(tvSize) : phoneSize;
  }

  private avatarDiameter(): number {
    return isTvMetrics() ? tv(TV_AVATAR_DIAMETER) : TOUCH_AVATAR_DIAMETER;
  }

  private focusScale(focusPercent: number): number {
    return 1 + (FOCUS_LIFT.button.scale - 1) * effectiveFocusPercent(focusPercent, DEFAULT_ACTIVE_RAIL_FACTOR);
  }

  private pinContinueEnabled(): boolean {
    return this.pinValue.length === PIN_LENGTH && !this.pinSubmitting;
  }

  build() {
    NavDestination() {
      // `activeColors()` is not tracked by ArkUI, so a theme change rebuilds the picker (keyed by the theme),
      // as Settings does; without it the picker stays in the old theme after Settings or the saved theme loads.
      Stack() {
        ForEach([this.themeSetting], (_theme: string) => {
          this.pageBody()
        }, (theme: string): string => theme)
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor(toResourceColor(activeColors().bg))
  }

  @Builder
  private pageBody(): void {
      Stack() {
        if (!isTvMetrics()) {
          // web `.profiles-page`: linear-gradient(145deg, surface, bg 72%) under a brand wash at 50% 48% (about 13 to 15%, out to 34% of the far corner)
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({ angle: 145, colors: [[toResourceColor(activeColors().surface), 0], [toResourceColor(activeColors().bg), 0.72]] })
          Column()
            .width('100%')
            .height('100%')
            .radialGradient({ center: ['50%', '48%'], radius: 151, colors: [['rgba(207, 49, 87, 0.15)', 0], ['rgba(207, 49, 87, 0)', 1]] })
        }
        if (this.viewState === ProfilesViewState.Ready && this.profiles.length > 0) {
          this.tvPicker()
        } else {
        Scroll() {
          Column({ space: Spacing.xl }) {
            Text($r('app.string.profiles_heading')).fontFamily(nunitoAt(700, HEADING_FONT_SIZE))
              .fontSize(HEADING_FONT_SIZE).lineHeight(webLineHeight(HEADING_FONT_SIZE)).halfLeading(true)
              .fontWeight(FontWeight.Bold)
              .fontColor(toResourceColor(activeColors().ink))

            if (this.viewState === ProfilesViewState.Loading) {
              AsyncState({ kind: AsyncStateKind.Loading })
            } else if (this.viewState === ProfilesViewState.Error) {
              AsyncState({
                kind: AsyncStateKind.Error,
                message: this.errorMessage,
                retryLabel: 'Retry',
                retry: () => {
                  this.loadProfiles();
                },
              })
            } else if (this.profiles.length === 0) {
              // Defensive only -- brief 4.7 guarantees at least one entry
              // (the caller's own account) even under `AuthMode::FullAccount`.
              AsyncState({ kind: AsyncStateKind.Empty, message: 'No profiles are available.' })
            } else {
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
                ForEach(
                  this.profiles,
                  (profile: AvailableProfileResponse) => {
                    Column({ space: Spacing.sm }) {
                      ProfileAvatar({
                        presetId: resolveAvatarPreset(profile.id),
                        diameter: this.avatarDiameter(),
                        onSelect: () => {
                          this.selectProfile(profile);
                        },
                      })

                      Text(profile.display_name).fontFamily(nunitoAt(400, PROFILE_NAME_FONT_SIZE))
                        .fontSize(PROFILE_NAME_FONT_SIZE).lineHeight(webLineHeight(PROFILE_NAME_FONT_SIZE)).halfLeading(true)
                        .fontColor(toResourceColor(activeColors().ink))

                      if (profile.is_current) {
                        Text($r('app.string.profiles_current_badge')).fontFamily(nunitoAt(400, PROFILE_STATUS_FONT_SIZE))
                          .fontSize(PROFILE_STATUS_FONT_SIZE).lineHeight(webLineHeight(PROFILE_STATUS_FONT_SIZE)).halfLeading(true)
                          .fontColor(toResourceColor(activeColors().accent))
                      } else if (profile.pin_locked) {
                        Text($r('app.string.profiles_pin_locked_badge')).fontFamily(nunitoAt(400, PROFILE_STATUS_FONT_SIZE))
                          .fontSize(PROFILE_STATUS_FONT_SIZE).lineHeight(webLineHeight(PROFILE_STATUS_FONT_SIZE)).halfLeading(true)
                          .fontColor(toResourceColor(activeColors().inkMuted))
                      }
                    }
                    .margin(TILE_MARGIN)
                    .opacity(profile.is_current ? 1 : 0.55)
                    .enabled(profile.is_current)
                  },
                  (profile: AvailableProfileResponse): string => profile.id
                )

                // No create-profile endpoint exists anywhere in the
                // contract (brief 4.7) -- this tile is a disabled
                // placeholder, not a call to an invented endpoint. Profile
                // management stays on Playarr Server's own admin surface.
                Column({ space: Spacing.sm }) {
                  Column() {
                    Text('+').fontFamily(nunitoAt(400, ADD_PROFILE_GLYPH_FONT_SIZE))
                      .fontSize(ADD_PROFILE_GLYPH_FONT_SIZE).lineHeight(webLineHeight(ADD_PROFILE_GLYPH_FONT_SIZE)).halfLeading(true)
                      .fontColor(toResourceColor(activeColors().inkMuted))
                  }
                  .width(this.avatarDiameter())
                  .height(this.avatarDiameter())
                  .borderRadius(Radii.circleFull)
                  .backgroundColor(toResourceColor(activeColors().surfaceSoft))
                  .justifyContent(FlexAlign.Center)
                  .alignItems(HorizontalAlign.Center)

                  Text($r('app.string.profiles_add_profile')).fontFamily(nunitoAt(400, PROFILE_NAME_FONT_SIZE))
                    .fontSize(PROFILE_NAME_FONT_SIZE).lineHeight(webLineHeight(PROFILE_NAME_FONT_SIZE)).halfLeading(true)
                    .fontColor(toResourceColor(activeColors().inkMuted))

                  Text($r('app.string.profiles_add_profile_hint')).fontFamily(nunitoAt(400, PROFILE_STATUS_FONT_SIZE))
                    .fontSize(PROFILE_STATUS_FONT_SIZE).lineHeight(webLineHeight(PROFILE_STATUS_FONT_SIZE)).halfLeading(true)
                    .fontColor(toResourceColor(activeColors().inkMuted))
                    .textAlign(TextAlign.Center)
                    .constraintSize({ maxWidth: this.avatarDiameter() + Spacing.xl })
                }
                .margin(TILE_MARGIN)
                .opacity(0.6)
                .enabled(false)
              }
              .width('100%')
            }

            Row({ space: Spacing.md }) {
            // Web `.profile-settings-button`: a round gear in the selected profile's actions, opening Settings.
            Stack() {
              Image($r('app.media.nav_settings'))
                .width(SETTINGS_ICON_SIZE)
                .height(SETTINGS_ICON_SIZE)
                .colorFilter(tintFilter(BRAND_PINK))
            }
            .width(SETTINGS_BUTTON_SIZE)
            .height(SETTINGS_BUTTON_SIZE)
            .borderRadius(SETTINGS_BUTTON_SIZE / 2)
            .backgroundColor(toResourceColorWithAlpha(activeColors().surfaceStrong, 0.7))
            .border({ width: 1, color: toResourceColorWithAlpha(activeColors().ink, 0.15) })
            .focusable(true)
            .onClick(() => {
              pushRoute(getNavStack(), ROUTES.Settings);
            })
            Button($r('app.string.sign_out'))
              .fontSize(PROFILE_NAME_FONT_SIZE)
              .fontWeight(FontWeight.Bold)
              .fontColor(toResourceColor(activeColors().onAccent))
              .backgroundColor(toResourceColor(activeColors().accent))
              .borderRadius(Radii.btn)
              .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.sm, bottom: Spacing.sm })
              .focusable(true)
              .onFocus(() => {
                this.setSignOutFocused(true);
              })
              .onBlur(() => {
                this.setSignOutFocused(false);
              })
              .scale({ x: this.focusScale(this.signOutFocusPercent), y: this.focusScale(this.signOutFocusPercent) })
              .onClick(() => {
                this.handleSignOut();
              })
            }
          }
          .width('100%')
          .padding(Spacing.xl)
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .height('100%')
        }

        if (this.pinTargetProfile !== null || this.sessionPinUnlock) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor(toResourceColorWithAlpha({ r: 0, g: 0, b: 0, a: 1 }, MODAL_SCRIM_ALPHA))

            Column({ space: Spacing.md }) {
              if (this.pinTargetProfile !== null) {
                ProfileAvatar({
                  presetId: resolveAvatarPreset(this.pinTargetProfile.id),
                  diameter: PIN_DIALOG_AVATAR_DIAMETER,
                  onSelect: () => {},
                })
              }

              Text($r('app.string.profiles_pin_title')).fontFamily(nunitoAt(700, PIN_TITLE_FONT_SIZE))
                .fontSize(PIN_TITLE_FONT_SIZE).lineHeight(webLineHeight(PIN_TITLE_FONT_SIZE)).halfLeading(true)
                .fontWeight(FontWeight.Bold)
                .fontColor(toResourceColor(activeColors().ink))

              Text(this.pinTargetProfile !== null ? this.pinTargetProfile.display_name : 'Enter your profile PIN to unlock this session.').fontFamily(nunitoAt(400, SUBHEADING_FONT_SIZE))
                .fontSize(SUBHEADING_FONT_SIZE).lineHeight(webLineHeight(SUBHEADING_FONT_SIZE)).halfLeading(true)
                .fontColor(toResourceColor(activeColors().inkSoft))

              TextInput({ text: this.pinValue, placeholder: '0000' })
                .type(InputType.Number)
                .maxLength(PIN_LENGTH)
                .textAlign(TextAlign.Center)
                .width(PIN_INPUT_WIDTH)
                .onChange((value: string) => {
                  this.onPinDigitsChange(value);
                })

              if (this.pinError.length > 0) {
                Text(this.pinError).fontFamily(nunitoAt(400, PROFILE_STATUS_FONT_SIZE))
                  .fontSize(PROFILE_STATUS_FONT_SIZE).lineHeight(webLineHeight(PROFILE_STATUS_FONT_SIZE)).halfLeading(true)
                  .fontColor(toResourceColor(activeColors().danger))
              }

              Row({ space: Spacing.md }) {
                Button($r('app.string.cancel'))
                  .fontSize(PROFILE_NAME_FONT_SIZE)
                  .fontColor(toResourceColor(activeColors().ink))
                  .backgroundColor(toResourceColor(activeColors().surfaceStrong))
                  .borderRadius(Radii.drawerButton)
                  .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.sm, bottom: Spacing.sm })
                  .focusable(true)
                  .onFocus(() => {
                    this.setPinCancelFocused(true);
                  })
                  .onBlur(() => {
                    this.setPinCancelFocused(false);
                  })
                  .scale({ x: this.focusScale(this.pinCancelFocusPercent), y: this.focusScale(this.pinCancelFocusPercent) })
                  .onClick(() => {
                    this.closePinPrompt();
                  })

                Button($r('app.string.profiles_pin_continue'))
                  .fontSize(PROFILE_NAME_FONT_SIZE)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(toResourceColor(activeColors().onAccent))
                  .backgroundColor(toResourceColor(activeColors().accent))
                  .borderRadius(Radii.drawerButton)
                  .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.sm, bottom: Spacing.sm })
                  .enabled(this.pinContinueEnabled())
                  .focusable(true)
                  .onFocus(() => {
                    this.setPinContinueFocused(true);
                  })
                  .onBlur(() => {
                    this.setPinContinueFocused(false);
                  })
                  .scale({ x: this.focusScale(this.pinContinueFocusPercent), y: this.focusScale(this.pinContinueFocusPercent) })
                  .onClick(() => {
                    this.submitPin();
                  })
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
            }
            .width(PIN_DIALOG_WIDTH)
            .padding(Spacing.xl)
            .backgroundColor(toResourceColor(activeColors().surface))
            .borderRadius(Radii.railPanel)
            .alignItems(HorizontalAlign.Center)
          }
          .width('100%')
          .height('100%')
        }
      }
      .width('100%')
      .height('100%')
      // On the rebuilt Stack: the NavDestination's own background does not repaint on a theme change.
      .backgroundColor(toResourceColor(activeColors().bg))
  }
}

/**
 * Registered in `profile/router_map.json` as the `Profiles` route's
 * `buildFunction` -- same zero-parameter passthrough pattern
 * `pages/Index.ets`'s `IndexBuilder` and `pages/DesignGallery.ets`'s
 * `DesignGalleryBuilder` already establish, since `Profiles` (per
 * `navigation/Routes.ets` / `navigation/NavStack.ets`) is one of the
 * routes pushed/replaced with no navigation parameters.
 */
@Builder
export function ProfilesBuilder(): void {
  Profiles()
}
