/**
 * Settings workspace, TV layout (web `pages/settings/SettingsIndex.tsx` with `SettingsLayout`): "Preferences"
 * with the open section as a pink kicker, the numbered section list on the left (480x92 rows from (154, 162),
 * the open one on surface-soft) and the open section's panel on the right. Geometry copies the live web TV
 * DOM at 1920x1080. Section numbers are web's own (they are ids, not positions).
 *
 * Here so far: Appearance (colour theme, saved for the next start), Player (the default audio language, on the
 * profile) and Server connection (the address in use). The other web sections land with 13.10018's later steps.
 */

import { nunito, arrowFont, nunitoAt, webLineHeight } from '../design/Typography';
import { activeColors, setThemeModeSetting, toResourceColor, toResourceColorWithAlpha } from '../design/Theme';
import type { ThemeModeSetting } from '../design/Theme';
import { isTvMetrics, tv, TvGeometry } from '../design/Metrics';
import { PageShell } from '../design/components/PageShell';
import { ChoiceSegments } from '../design/components/ChoiceSegments';
import { SelectField, themeChoices } from '../design/components/SelectField';
import type { AudioLanguage } from '../core/AudioLanguages';
import { AUDIO_LANGUAGES, normaliseAudioLanguage, audioLanguageLabel } from '../core/AudioLanguages';
import { getPlayerPreferences, updatePlayerPreferences, getProfilePinSetting, updateProfilePinSetting } from '../data/ProfileRepository';
import { clearAllResumeChoices } from '../data/CatalogRepository';
import type { Choice } from '../design/components/ChoiceSegments';

import { getServerDirectory, saveThemeChoice, loadPlayerDefaults, savePlayerDefault, loadAppearance, saveAppearance, savedLanguageChoice, saveLanguageChoice, deviceLanguageTag } from '../AppContainer';
import { t, LANGUAGE_NAMES, SUPPORTED_LANGUAGES, resolveLanguage, setCurrentLanguage } from '../core/Language';
import { getNavStack, replaceRoute } from '../navigation/NavStack';
import { ROUTES } from '../navigation/Routes';
import { InvitePanel } from '../design/components/InvitePanel';
import { ProfileAvatarPanel } from '../design/components/ProfileAvatarPanel';
import { HomeRailsPanel } from '../design/components/HomeRailsPanel';
import { YourDataPanel } from '../design/components/YourDataPanel';
import { QualityMatrix } from '../design/components/QualityMatrix';
import { fitLineText } from '../design/components/FitLine';
import { ORIGINAL_QUALITY, normaliseQuality, normaliseSubtitleMode, normaliseSubtitleLanguage } from '../core/PlayerDefaults';


interface SettingsSection {
  id: string;
  number: string;
  title: string;
}

const APPEARANCE: string = 'appearance';
const PLAYER: string = 'player';
const SERVER: string = 'server';
// Web `PRODUCT_SETTINGS_SECTIONS` without the admin-only Request latency (08), in web's order. Titles and copy are
// read when a page builds (`t()`), so a language change shows on the next build; text with no web key yet stays English.
const LANGUAGE: string = 'language';
const SECTION_KEYS: Map<string, string> = new Map<string, string>([
  [APPEARANCE, 'appearance'], ['profile-avatar', 'profileAvatar'], [LANGUAGE, 'language'], [PLAYER, 'player'],
  [SERVER, 'server'], ['profile-lock', 'profileLock'], ['invite', 'invite'], ['remote', 'remote'], ['your-data', 'yourData'],
]);
const SECTION_ENGLISH: Map<string, string> = new Map<string, string>([
  [APPEARANCE, 'Appearance'], ['profile-avatar', 'Profile avatar'], [LANGUAGE, 'Language'], [PLAYER, 'Player'],
  [SERVER, 'Server connection'], ['profile-lock', 'Profile lock'], ['invite', 'Invite a friend'], ['remote', 'Phone remote'],
  ['your-data', 'Your data'], ['home', 'Customise Home'],
]);
const SECTION_COPY_ENGLISH: Map<string, string> = new Map<string, string>([
  [PLAYER, 'Choose how Playarr should start quality, subtitles and audio.'],
  ['home', 'Choose which rails appear on Home and in what order.'],
]);
const SECTION_ORDER: string[] = [APPEARANCE, 'profile-avatar', LANGUAGE, PLAYER, SERVER, 'profile-lock', 'invite', 'remote', 'your-data', 'home'];
const SECTION_NUMBERS: string[] = ['01', '02', '03', '04', '05', '06', '07', '09', '10', '11'];

function sectionTitleOf(id: string): string {
  const key: string | undefined = SECTION_KEYS.get(id);
  return key !== undefined ? t('settings.index.' + key + '.title', SECTION_ENGLISH.get(id) ?? '') : t('pages.home.customise.title', 'Customise Home');
}

function sectionCopyOf(id: string): string {
  if (id === LANGUAGE) {
    return t('settings.language.description', 'Follow this device or keep a language fixed.');
  }
  const key: string | undefined = SECTION_KEYS.get(id);
  return t(key !== undefined ? 'settings.index.' + key + '.description' : '', SECTION_COPY_ENGLISH.get(id) ?? '');
}

function buildSections(): SettingsSection[] {
  return SECTION_ORDER.map((id: string, index: number): SettingsSection => ({ id: id, number: SECTION_NUMBERS[index], title: sectionTitleOf(id) }));
}
function HOME_VIEW_CHOICES(): Choice[] {
  return [
    { value: 'thumbnail', label: t('settings.appearance.homeViewThumbnail', 'Thumbnails') },
    { value: 'cover', label: t('settings.appearance.homeViewCover', 'Covers') },
  ];
}
// web's size words are lower case and shown capitalised; Thai and Japanese have no case
function upperFirst(text: string): string {
  return text.charAt(0).toUpperCase() + text.slice(1);
}
function ARTWORK_SIZE_CHOICES(): Choice[] {
  return [
    { value: 'small', label: upperFirst(t('pages.library.sizeSmall', 'small')), name: t('pages.library.sizeSmall', 'small') },
    { value: 'medium', label: t('quality.level.medium', 'Medium'), name: t('quality.level.medium', 'Medium').toLowerCase() },
    { value: 'large', label: upperFirst(t('pages.library.sizeLarge', 'large')), name: t('pages.library.sizeLarge', 'large') },
  ];
}
function SUBTITLE_MODE_CHOICES(): Choice[] {
  return [
    { value: 'off', label: t('settings.playerPreferences.subtitlesOff', 'Off') },
    { value: 'forced', label: t('settings.playerPreferences.subtitlesForced', 'Forced only') },
    { value: 'always', label: t('settings.playerPreferences.subtitlesAlways', 'Always on') },
  ];
}
const AUDIO_CHOICES: Choice[] = AUDIO_LANGUAGES.map((language: AudioLanguage): Choice => ({ value: language.value, label: language.label }));

// Web `.settings-option`: 480x92 rows from (154, 162); number at +32/+24, title at +92, arrow at +432.
const LIST_TOP: number = 162;
const ROW_WIDTH: number = 470.4; // web row box 470.41
const ROW_HEIGHT: number = 91.89;
const NUMBER_LEFT: number = 32;
const NUMBER_TOP: number = 28.3;
const NUMBER_SIZE: number = 9.92;
const TITLE_LEFT: number = 92;
const TITLE_SIZE: number = 29.6;
const TITLE_LETTER_SPACING: number = -1.23; // web -1.036; ArkUI lays the run out 2 wider
const ARROW_LEFT: number = 422.6; // the unselected rows sit 5 px further left
const ARROW_SIZE: number = 20.8;
// Web `.settings-section-content`: the panel copy starts at (774, 210), 1042 wide.
const PANEL_LEFT: number = 774;
const PANEL_TOP: number = 216;
const PANEL_WIDTH: number = 1042;
const PANEL_TEXT_SIZE: number = 13.824;
const SETTING_CARD_TOP: number = 1 + 34 + 1.77 + 1.27 - 1.3; // web: from a setting's top rule to its heading (the rule's own px included)
/** Phone: the panel is the page width less 16 each side (the 360 vp web phone width). */
const TOUCH_PANEL_WIDTH: number = 328;

@Component
export struct SettingsScreen {
  @StorageProp('colorMode') private sysColorMode: ColorMode = ColorMode.LIGHT;
  @StorageProp('themeModeSetting') private themeSetting: ThemeModeSetting = 'system';
  @StorageProp('tvScaleFactor') private trackedTvScale: number = 1;

  @State private openSection: string = APPEARANCE;
  /** Phone: false shows the section list, true the open section's panel. */
  @State private sectionOpen: boolean = false;

  /** A phone row's description on one line: the web row clips it at 228.5 vp with a real "…". */
  private rowCopy(id: string): string {
    return fitLineText(this.getUIContext(), sectionCopyOf(id), 10.88, 400, 228.5, isTvMetrics() ? 0 : -0.084); // the tracking the row's Text is drawn with
  }
  @State private audioLanguage: string = 'en';
  /** Web's player preference status: loading, ready, saving or an error message. */
  @State private audioStatus: string = 'loading';
  /** Device-local playback defaults (web lib/playerDefaults). */
  @State private defaultQuality: string = ORIGINAL_QUALITY;
  @State private subtitleMode: string = 'off';
  @State private subtitleLanguage: string = 'en';
  @State private audioError: string = '';
  @State private resumeResetStatus: string = 'idle';
  @State private resumeResetError: string = '';
  /** Profile lock: 'loading', 'ready', 'saving', 'saved' or an error message in `lockError`. */
  @State private lockStatus: string = 'loading';
  @State private pinLocked: boolean = false;
  @State private pinDraft: string = '';
  @State private lockError: string = '';
  @State private homeView: string = 'thumbnail';
  @State private artworkSize: string = 'medium';
  /** Settings > Language: 'system' or a fixed language. */
  @State private languageChoice: string = 'system';

  aboutToAppear(): void {
    this.loadAudioLanguage();
    savedLanguageChoice().then((value: string) => { this.languageChoice = value; });
    this.loadDefaults();
    this.loadAppearanceChoices();
    this.loadPinSetting();
  }

  private async loadPinSetting(): Promise<void> {
    const result = await getProfilePinSetting();
    if (result.kind === 'ok') {
      this.pinLocked = result.value.pin_locked;
      this.lockStatus = 'ready';
    } else {
      this.lockStatus = 'error';
      this.lockError = 'The server could not be reached.';
    }
  }

  /** Web `handleProfilePinSave` / `handleProfilePinRemove`: four digits set or replace the PIN, null removes it. */
  private async savePin(remove: boolean): Promise<void> {
    if (this.lockStatus === 'loading' || this.lockStatus === 'saving') {
      return;
    }
    if (!remove && this.pinDraft.length !== 4) {
      this.lockStatus = 'error';
      this.lockError = t('settings.profileLock.errorFourDigits', 'Enter exactly four digits.');
      return;
    }
    this.lockStatus = 'saving';
    const result = await updateProfilePinSetting(remove ? null : this.pinDraft);
    if (result.kind === 'ok') {
      this.pinLocked = result.value.pin_locked;
      this.pinDraft = '';
      this.lockStatus = 'saved';
    } else {
      this.lockStatus = 'error';
      this.lockError = 'The server could not be reached.';
    }
  }

  private lockStatusText(): string {
    if (this.lockStatus === 'loading') {
      return t('settings.profileLock.loading', 'Loading profile lock…');
    }
    if (this.lockStatus === 'saving') {
      return t('settings.profileLock.updating', 'Updating profile lock…');
    }
    if (this.lockStatus === 'error') {
      return this.lockError;
    }
    return this.pinLocked ? t('settings.profileLock.lockOn', 'PIN lock is on.') : t('settings.profileLock.lockOff', 'PIN lock is off.');
  }

  private async loadAppearanceChoices(): Promise<void> {
    const stored = await loadAppearance();
    this.homeView = stored[0] === 'cover' ? 'cover' : 'thumbnail';
    this.artworkSize = stored[1] === 'small' || stored[1] === 'large' ? stored[1] : 'medium';
  }

  private async loadDefaults(): Promise<void> {
    const stored = await loadPlayerDefaults();
    this.defaultQuality = normaliseQuality(stored[0]);
    this.subtitleMode = normaliseSubtitleMode(stored[1]);
    this.subtitleLanguage = normaliseSubtitleLanguage(stored[2]);
  }

  private setDefault(which: string, value: string): void {
    if (which === 'quality') {
      this.defaultQuality = value;
    } else if (which === 'subtitleMode') {
      this.subtitleMode = value;
    } else {
      this.subtitleLanguage = value;
    }
    savePlayerDefault(which, value);
  }

  private async loadAudioLanguage(): Promise<void> {
    const result = await getPlayerPreferences();
    if (result.kind === 'ok') {
      this.audioLanguage = normaliseAudioLanguage(result.value.preferred_audio_language);
      this.audioStatus = 'ready';
    } else {
      this.audioStatus = 'error';
      this.audioError = 'The server could not be reached.';
    }
  }

  private async chooseAudioLanguage(next: string): Promise<void> {
    if (next === this.audioLanguage || this.audioStatus === 'loading' || this.audioStatus === 'saving') {
      return;
    }
    const previous = this.audioLanguage;
    this.audioLanguage = next;
    this.audioStatus = 'saving';
    const result = await updatePlayerPreferences({ preferred_audio_language: next });
    if (result.kind === 'ok') {
      this.audioLanguage = normaliseAudioLanguage(result.value.preferred_audio_language);
      this.audioStatus = 'ready';
    } else {
      this.audioLanguage = previous;
      this.audioStatus = 'error';
      this.audioError = 'The server could not be reached.';
    }
  }

  private audioStatusText(): string {
    const language = audioLanguageLabel(this.audioLanguage);
    if (this.audioStatus === 'loading') {
      return t('settings.playerPreferences.statusLoading', 'Loading your player preference…');
    }
    if (this.audioStatus === 'saving') {
      return 'Saving ' + language + '…';
    }
    if (this.audioStatus === 'error') {
      return 'Could not update the player preference (' + this.audioError + ').';
    }
    return language + ' will be selected when it is available.';
  }

  private panelWidth(): number {
    return isTvMetrics() ? PANEL_WIDTH : TOUCH_PANEL_WIDTH;
  }

  private sectionTitle(): string {
    const open = buildSections().find((section: SettingsSection) => section.id === this.openSection);
    return open !== undefined ? open.title : '';
  }

  /** Web's rows are 91.89 high; the TV lays out in whole pixels, so each row takes the height that keeps its top on web's fractional one. */
  private rowHeightOf(section: SettingsSection): number {
    const at = buildSections().findIndex((s: SettingsSection): boolean => s.id === section.id);
    if (!isTvMetrics() || at < 0) {
      return tv(ROW_HEIGHT);
    }
    return Math.round(ROW_HEIGHT * (at + 1)) - Math.round(ROW_HEIGHT * at);
  }

  @Builder
  private sectionRow(section: SettingsSection): void {
    Stack({ alignContent: Alignment.TopStart }) {
      Text(section.number).fontFamily(nunitoAt(700, tv(NUMBER_SIZE)))
        .fontSize(tv(NUMBER_SIZE)).lineHeight(webLineHeight(tv(NUMBER_SIZE))).halfLeading(true)
        .fontWeight(FontWeight.Bold)
        .fontColor(toResourceColor(activeColors().ink))
        .position({ x: tv(NUMBER_LEFT), y: tv(NUMBER_TOP) })
      Text(section.title).fontFamily(nunitoAt(480, tv(TITLE_SIZE)))
        .fontSize(tv(TITLE_SIZE)).lineHeight(webLineHeight(tv(TITLE_SIZE))).halfLeading(true)
        .fontWeight(FontWeight.Medium)
        .letterSpacing((tv(TITLE_LETTER_SPACING)) + (isTvMetrics() ? -0.185 : 0))
        .fontColor(toResourceColor(activeColors().ink))
        .height(tv(ROW_HEIGHT))
        .position({ x: tv(TITLE_LEFT), y: -1.5 }) // web's title box sits 1.5 higher
      Text('→').fontFamily(arrowFont(400))
        .fontSize(tv(ARROW_SIZE)).lineHeight(webLineHeight(tv(ARROW_SIZE))).halfLeading(true)
        .fontColor(toResourceColor(section.id === this.openSection ? activeColors().ink : activeColors().inkMuted))
        .height(tv(ROW_HEIGHT))
        .position({ x: tv(section.id === this.openSection ? ARROW_LEFT : ARROW_LEFT - 5), y: -1.5 })
    }
    .width(tv(ROW_WIDTH))
    .height(this.rowHeightOf(section))
    .accessibilityText(section.number + ' ' + section.title).accessibilityRole(AccessibilityRoleType.HYPERLINK).accessibilityGroup(true)
    .backgroundColor(section.id === this.openSection ? toResourceColor(activeColors().surfaceSoft) : Color.Transparent)
    .focusable(true)
    .onFocus(() => {
      this.openSection = section.id;
    })
    .onClick(() => {
      this.openSection = section.id;
    })
  }

  @Builder
  private appearancePanel(): void {
    ChoiceSegments({
      heading: t('settings.appearance.colourThemeLabel', 'Colour theme'),
      choices: themeChoices().map((c: Choice): Choice => ({ value: c.value, label: c.label, name: c.label.toLowerCase() })),
      selected: this.themeSetting,
      large: true,
      lowerLabels: true,
      sectionWidth: this.panelWidth(),
      onChoose: (value: string) => {
        setThemeModeSetting(value as ThemeModeSetting);
        saveThemeChoice(value as ThemeModeSetting);
      },
    })
    Column() {
    ChoiceSegments({
      heading: t('settings.appearance.homeViewTitle', 'Home screen artwork'),
      description: t('settings.appearance.homeViewDescription', 'Show portrait covers instead of wide media thumbnails on the home screen.'),
      choices: HOME_VIEW_CHOICES(),
      selected: this.homeView,
      large: true,
      sectionWidth: this.panelWidth(),
      trailingGap: false,
      onChoose: (value: string) => {
        this.homeView = value;
        saveAppearance('homeView', value);
      },
    })
    }
    .width(tv(this.panelWidth()))
    .padding({ top: tv(SETTING_CARD_TOP) })
    .margin({ bottom: tv(30.23) }) // web: the 30.2 px gap lies between the setting boxes, outside their rules
    .border({ width: { top: 1 }, color: toResourceColorWithAlpha(activeColors().ink, 0.083) }) // web: the setting's own box, a 1 px rule on its top edge
    Column() {
    ChoiceSegments({
      heading: t('settings.appearance.artworkSizeTitle', 'Artwork size'),
      description: t('settings.appearance.artworkSizeDescription', 'Sets the size of posters and thumbnails everywhere: Home, Library, Search and more.'),
      choices: ARTWORK_SIZE_CHOICES(),
      selected: this.artworkSize,
      large: true,
      sectionWidth: this.panelWidth(),
      trailingGap: false,
      onChoose: (value: string) => {
        this.artworkSize = value;
        saveAppearance('artworkSize', value);
      },
    })
    }
    .width(tv(this.panelWidth()))
    .padding({ top: tv(SETTING_CARD_TOP) })
    .margin({ bottom: tv(30.23) }) // web: the 30.2 px gap lies between the setting boxes, outside their rules
    .border({ width: { top: 1 }, color: toResourceColorWithAlpha(activeColors().ink, 0.083) })
  }

  @Builder
  private panelHeading(title: string, description: string): void {
    Text(title).fontFamily(nunitoAt(500, tv(26.4)))
      .fontSize(tv(26.4)).lineHeight(webLineHeight(tv(26.4))).halfLeading(true)
      .fontWeight(FontWeight.Medium)
      .letterSpacing(tv(-0.924))
      .fontColor(toResourceColor(activeColors().ink))
    Text(description).fontFamily(nunitoAt(400, tv(PANEL_TEXT_SIZE)))
      .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
      .fontColor(toResourceColor(activeColors().inkSoft))
  }

  /** Web's Player section: Default quality, Default subtitles, Default audio track, then the device note. */
  @Builder
  private playerPanel(): void {
    Scroll() {
      Column({ space: tv(16) }) {
        this.panelHeading(t('settings.playerPreferences.qualityTitle', 'Default quality'), 'Start playback at this quality when your connection allows it.')
        QualityMatrix({
          selected: this.defaultQuality,
          matrixWidth: this.panelWidth(),
          onChoose: (id: string): void => {
            this.setDefault('quality', id);
          },
        })
        this.panelHeading(t('settings.playerPreferences.subtitlesTitle', 'Default subtitles'), 'Choose when subtitles start, and in which language.')
        ChoiceSegments({
          heading: '',
          choices: SUBTITLE_MODE_CHOICES(),
          selected: this.subtitleMode,
          sectionWidth: this.panelWidth(),
          onChoose: (value: string): void => {
            this.setDefault('subtitleMode', value);
          },
        })
        if (this.subtitleMode !== 'off') {
          SelectField({
            options: AUDIO_CHOICES,
            value: this.subtitleLanguage,
            selectWidth: this.panelWidth(),
            onChange: (value: string): void => {
              this.setDefault('subtitleLanguage', value);
            },
          })
        }
        this.panelHeading(t('settings.playerPreferences.audioTitle', 'Default audio track'), t('settings.playerPreferences.audioDescription', 'Prefer this audio language whenever a matching track is available.'))
        SelectField({
          options: AUDIO_CHOICES,
          value: this.audioLanguage,
          selectWidth: this.panelWidth(),
          disabled: this.audioStatus === 'loading' || this.audioStatus === 'saving',
          onChange: (value: string): void => {
            this.chooseAudioLanguage(value);
          },
        })
        Text(this.audioStatusText()).fontFamily(nunitoAt(400, tv(PANEL_TEXT_SIZE)))
          .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
          .fontColor(toResourceColor(this.audioStatus === 'error' ? activeColors().danger : activeColors().inkSoft))
        this.panelHeading(
          t('settings.playerPreferences.resumeAnswersTitle', 'Resume prompts'),
          t('settings.playerPreferences.resumeAnswersDescription', 'Forget every recorded Start/Resume answer across all series so Playarr asks again when needed.')
        )
        Button(t('settings.playerPreferences.resumeAnswersAction', 'Forget recorded resume answers'))
          .fontFamily(nunitoAt(700, tv(PANEL_TEXT_SIZE)))
          .fontSize(tv(PANEL_TEXT_SIZE))
          .fontColor(toResourceColor(activeColors().ink))
          .backgroundColor(toResourceColor(activeColors().surfaceSoft))
          .border({ width: tv(1), color: toResourceColorWithAlpha(activeColors().line, 0.24) })
          .borderRadius(tv(10))
          .height(tv(48))
          .padding({ left: tv(20), right: tv(20) })
          .enabled(this.resumeResetStatus !== 'saving')
          .onClick((): void => {
            void this.forgetResumeAnswers();
          })
        if (this.resumeResetStatus === 'done') {
          Text(t('settings.playerPreferences.resumeAnswersDone', 'Resume answers cleared. Playarr will ask again.'))
            .fontFamily(nunitoAt(400, tv(PANEL_TEXT_SIZE)))
            .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
            .fontColor(toResourceColor(activeColors().inkSoft))
        } else if (this.resumeResetStatus === 'error') {
          Text(t('settings.playerPreferences.resumeAnswersError', 'Could not clear recorded resume answers ({{message}}).').replace('{{message}}', this.resumeResetError))
            .fontFamily(nunitoAt(400, tv(PANEL_TEXT_SIZE)))
            .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
            .fontColor(toResourceColor(activeColors().danger))
        }
        Text('Quality and subtitle defaults are saved on this device. Audio language follows your profile.').fontFamily(nunitoAt(400, tv(PANEL_TEXT_SIZE)))
          .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
          .fontColor(toResourceColor(activeColors().inkMuted))
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ bottom: tv(60) })
    }
    .width(tv(this.panelWidth()))
    .height(isTvMetrics() ? tv(1080 - PANEL_TOP) : '100%')
    .scrollBar(BarState.Off)
    .align(Alignment.TopStart)
  }

  private async forgetResumeAnswers(): Promise<void> {
    if (this.resumeResetStatus === 'saving') {
      return;
    }
    this.resumeResetStatus = 'saving';
    this.resumeResetError = '';
    const result = await clearAllResumeChoices();
    if (result.kind === 'ok') {
      this.resumeResetStatus = 'done';
    } else if (result.kind === 'network_failure') {
      this.resumeResetStatus = 'error';
      this.resumeResetError = result.message;
    } else {
      this.resumeResetStatus = 'error';
      this.resumeResetError = String(result.status);
    }
  }

  /** Web's Profile lock: a label, a four-digit PIN field with Set PIN / Replace, the lock status and Remove PIN. */
  @Builder
  private profileLockPanel(): void {
    Column({ space: tv(16) }) {
      Text(this.pinLocked ? t('settings.profileLock.replacePinLabel', 'Replace PIN') : t('settings.profileLock.newPinLabel', 'New PIN')).fontFamily(nunitoAt(700, tv(PANEL_TEXT_SIZE)))
        .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
        .fontWeight(FontWeight.Bold)
        .fontColor(toResourceColor(activeColors().ink))
      Row({ space: tv(12) }) {
        TextInput({ text: this.pinDraft, placeholder: '••••' })
          .type(InputType.NUMBER_PASSWORD)
          .maxLength(4)
          .fontSize(tv(15.36))
          .fontColor(toResourceColor(activeColors().ink))
          .placeholderColor(toResourceColor(activeColors().inkMuted))
          .backgroundColor(toResourceColor(activeColors().surfaceSoft))
          .width(tv(268))
          .height(tv(48))
          .enabled(this.lockStatus !== 'loading' && this.lockStatus !== 'saving')
          .onChange((value: string) => {
            this.pinDraft = value;
          })
        Text(this.lockStatus === 'saving' ? t('settings.profileLock.saving', 'Saving…') : this.pinLocked ? t('settings.profileLock.replace', 'Replace') : t('settings.profileLock.setPin', 'Set PIN')).fontFamily(nunitoAt(700, tv(PANEL_TEXT_SIZE)))
          .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
          .fontWeight(FontWeight.Bold)
          .fontColor(toResourceColor(this.pinDraft.length === 4 ? activeColors().bg : activeColors().inkMuted))
          .backgroundColor(this.pinDraft.length === 4 ? toResourceColor(activeColors().ink) : toResourceColorWithAlpha(activeColors().surfaceSoft, 0.64))
          .borderRadius(tv(24))
          .padding({ left: tv(24), right: tv(24), top: tv(14), bottom: tv(14) })
          .focusable(true)
          .onClick(() => {
            this.savePin(false);
          })
      }
      Row({ space: tv(16) }) {
        Text(this.lockStatusText()).fontFamily(nunitoAt(400, tv(PANEL_TEXT_SIZE)))
          .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
          .fontColor(toResourceColor(this.lockStatus === 'error' ? activeColors().danger : activeColors().inkSoft))
        if (this.pinLocked) {
          Text('Remove PIN').fontFamily(nunitoAt(700, tv(PANEL_TEXT_SIZE)))
            .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
            .fontWeight(FontWeight.Bold)
            .fontColor(toResourceColor(activeColors().ink))
            .backgroundColor(toResourceColorWithAlpha(activeColors().surfaceSoft, 0.64))
            .borderRadius(tv(20))
            .padding({ left: tv(18), right: tv(18), top: tv(10), bottom: tv(10) })
            .focusable(true)
            .onClick(() => {
              this.savePin(true);
            })
        }
      }
    }
    .width(tv(this.panelWidth()))
    .alignItems(HorizontalAlign.Start)
  }

  /** A section whose controls are not built yet: its title and web's one-line description. */
  @Builder
  private pendingPanel(): void {
    Column({ space: tv(16) }) {
      Text(this.sectionTitle()).fontFamily(nunitoAt(500, tv(26.4)))
        .fontSize(tv(26.4)).lineHeight(webLineHeight(tv(26.4))).halfLeading(true)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(tv(-0.924))
        .fontColor(toResourceColor(activeColors().ink))
      Text(sectionCopyOf(this.openSection)).fontFamily(nunitoAt(400, tv(PANEL_TEXT_SIZE)))
        .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
        .fontColor(toResourceColor(activeColors().inkSoft))
    }
    .width(tv(this.panelWidth()))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private languagePanel(): void {
    ChoiceSegments({
      heading: t('settings.language.title', 'Language'),
      choices: this.languageChoices(),
      selected: this.languageChoice,
      large: true,
      sectionWidth: this.panelWidth(),
      onChoose: (value: string) => {
        this.languageChoice = value;
        setCurrentLanguage(resolveLanguage(value, deviceLanguageTag()));
        void saveLanguageChoice(value);
        // Rebuild the page so every label reads in the new language at once.
        replaceRoute(getNavStack(), ROUTES.Settings);
      },
    })
  }

  private languageChoices(): Choice[] {
    const choices: Choice[] = [{ value: 'system', label: t('settings.language.optionSystem', 'Auto') }];
    for (const language of SUPPORTED_LANGUAGES) {
      choices.push({ value: language, label: LANGUAGE_NAMES[language] });
    }
    return choices;
  }

  @Builder
  private serverPanel(): void {
    Column({ space: tv(16) }) {
      Text('Server connection').fontFamily(nunitoAt(500, tv(26.4)))
        .fontSize(tv(26.4)).lineHeight(webLineHeight(tv(26.4))).halfLeading(true)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(tv(-0.924))
        .fontColor(toResourceColor(activeColors().ink))
      Text(getServerDirectory().getActiveBaseUrl() ?? 'No server connected.').fontFamily(nunitoAt(400, tv(PANEL_TEXT_SIZE)))
        .fontSize(tv(PANEL_TEXT_SIZE)).lineHeight(webLineHeight(tv(PANEL_TEXT_SIZE))).halfLeading(true)
        .fontColor(toResourceColor(activeColors().inkSoft))
    }
    .width(tv(this.panelWidth()))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private pageContent(): void {
    Column() {
      ForEach(buildSections(), (section: SettingsSection) => {
        this.sectionRow(section)
      }, (section: SettingsSection): string => `${section.id}:${section.id === this.openSection}`)
    }
    .position({ x: tv(TvGeometry.titlePanelLeft), y: tv(LIST_TOP) })
    Column() {
      if (this.openSection === APPEARANCE) {
        this.appearancePanel()
      } else if (this.openSection === LANGUAGE) {
        this.languagePanel()
      } else if (this.openSection === PLAYER) {
        this.playerPanel()
      } else if (this.openSection === SERVER) {
        this.serverPanel()
      } else if (this.openSection === 'profile-lock') {
        this.profileLockPanel()
      } else if (this.openSection === 'home') {
        HomeRailsPanel({ panelWidth: this.panelWidth() })
      } else if (this.openSection === 'profile-avatar') {
        ProfileAvatarPanel()
      } else if (this.openSection === 'invite') {
        InvitePanel({ panelWidth: this.panelWidth() })
      } else if (this.openSection === 'your-data') {
        YourDataPanel({ panelWidth: this.panelWidth() })
      } else {
        this.pendingPanel()
      }
    }
    .position({ x: tv(PANEL_LEFT), y: tv(PANEL_TOP) })
  }

  /** Phone: the numbered section list (number, title, one line of copy, arrow); a tap opens the section's panel. */
  @Builder
  private touchContentBody(): void {
    if (this.sectionOpen) {
      Scroll() {
        Column() {
          if (this.openSection === APPEARANCE) {
            this.appearancePanel()
          } else if (this.openSection === LANGUAGE) {
            this.languagePanel()
          } else if (this.openSection === PLAYER) {
            this.playerPanel()
          } else if (this.openSection === SERVER) {
            this.serverPanel()
          } else if (this.openSection === 'profile-lock') {
            this.profileLockPanel()
          } else if (this.openSection === 'home') {
            HomeRailsPanel({ panelWidth: this.panelWidth() })
          } else if (this.openSection === 'profile-avatar') {
            ProfileAvatarPanel()
          } else if (this.openSection === 'invite') {
            InvitePanel({ panelWidth: this.panelWidth() })
          } else if (this.openSection === 'your-data') {
            YourDataPanel({ panelWidth: this.panelWidth() })
          } else {
            this.pendingPanel()
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
    } else {
      Column() {
        ForEach(buildSections(), (section: SettingsSection) => {
          // Web phone `.settings-option`: 328 x 88 rows (16 vp page margin), number at +12/+14, copy at +56, arrow centred at +310.
          Stack({ alignContent: Alignment.TopStart }) {
            Text(section.number).fontFamily(nunitoAt(760, 8.96))
              .fontSize(8.96)
              .fontWeight(FontWeight.Bold)
              .lineHeight(webLineHeight(8.96)).halfLeading(true)
              .fontColor(toResourceColor(activeColors().ink))
              .position({ x: 12, y: 15.3 })
            Column({ space: 2.4 }) {
              Text(section.title).fontFamily(nunitoAt(480, 16))
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .lineHeight(webLineHeight(16)).halfLeading(true)
                .letterSpacing((-0.54) + (!isTvMetrics() ? -0.212 : 0))
                .fontColor(toResourceColor(activeColors().ink))
              Text(this.rowCopy(section.id)).fontFamily(nunitoAt(400, 10.88))
                .fontSize(10.88).letterSpacing((!isTvMetrics() ? -0.084 : 0))
                .lineHeight(webLineHeight(10.88)).halfLeading(true)
                .fontColor(toResourceColor(activeColors().ink))
                .maxLines(1)
            }
            .alignItems(HorizontalAlign.Start)
            .width(340)
            .position({ x: 56, y: 22.9 })
            Text('→').fontFamily(arrowFont(400))
              .fontSize(20.8).lineHeight(webLineHeight(20.8)).halfLeading(true)
              .fontColor(toResourceColor(section.id === this.openSection ? activeColors().ink : activeColors().inkMuted))
              .height(88)
              .position({ x: section.id === this.openSection ? 300.2 : 295.2, y: -0.6 }) // web: the unselected rows' arrow sits 5 vp further left
          }
          .accessibilityText(section.number + ' ' + section.title + ' ' + this.rowCopy(section.id)).accessibilityRole(AccessibilityRoleType.HYPERLINK).accessibilityGroup(true)
          .width(328)
          .height(88)
          .margin({ left: 16, right: 16 })
          .backgroundColor(section.id === this.openSection ? toResourceColor(activeColors().surfaceSoft) : Color.Transparent)
          .onClick(() => {
            this.openSection = section.id;
            this.sectionOpen = true;
          })
        }, (section: SettingsSection): string => `${section.id}:${section.id === this.openSection}`)
      }
      .width('100%')
      .height('100%')
      .padding({ top: 12 }) // web's first row starts 12 vp below the header
    }
  }

  build() {
    NavDestination() {
      PageShell({
        railFrostWidthPct: 65,
        railFrostFullBox: false, // web: the detail panel is its own 65% wide box
        stageWash: isTvMetrics(), // web: the page's `.tv-stage-wash` is a full-page box under the panel
        title: t('settings.index.title', 'Preferences'),
        backLabel: 'Settings',
        backRole: 'button',
        touch: true,
        selectedId: '',
        kicker: this.sectionOpen || isTvMetrics() ? this.sectionTitle() : '',
        touchContent: (): void => {
          this.touchContentBody();
        },
        content: (): void => {
          this.pageContent();
        },
      })
    }
    .hideTitleBar(true)
  }
}

/** Registered in `profile/router_map.json` as the `Settings` route's `buildFunction`. */
@Builder
export function SettingsBuilder(): void {
  SettingsScreen()
}
