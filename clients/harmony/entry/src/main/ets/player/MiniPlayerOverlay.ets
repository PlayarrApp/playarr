/**
 * Floating corner mini-player overlay rendered in `pages/Index.ets` while
 * playback is minimised across page navigation (matching web's
 * `.player-page.is-minimised` styling and D-pad/click actions).
 */

import { image } from '@kit.ImageKit';

import { nunitoAt, webLineHeight } from '../design/Typography';
import { isTvMetrics, tv } from '../design/Metrics';
import { toResourceColor, toResourceColorWithAlpha } from '../design/Theme';
import { BRAND_PINK } from '../core/Tokens';
import type { RgbaColor } from '../core/Tokens';
import { formatMiniPlayerTime, miniPlayerProgressRatio } from '../core/MiniPlayer';
import { t } from '../core/Language';

import {
  MINI_PLAYER_ARTWORK_KEY,
  MINI_PLAYER_DURATION_MS_KEY,
  MINI_PLAYER_IS_PLAYING_KEY,
  MINI_PLAYER_POSITION_MS_KEY,
  MINI_PLAYER_TITLE_KEY,
  playerSessionStore,
} from './PlayerSessionStore';

const MINI_BG: RgbaColor = { r: 12, g: 10, b: 11, a: 1 };
const MINI_INK: RgbaColor = { r: 255, g: 255, b: 255, a: 1 };

@Component
export struct MiniPlayerOverlay {
  @StorageProp(MINI_PLAYER_TITLE_KEY) private title: string = '';
  @StorageProp(MINI_PLAYER_POSITION_MS_KEY) private positionMs: number = 0;
  @StorageProp(MINI_PLAYER_DURATION_MS_KEY) private durationMs: number = 0;
  @StorageProp(MINI_PLAYER_IS_PLAYING_KEY) private isPlaying: boolean = false;
  @StorageProp(MINI_PLAYER_ARTWORK_KEY) private artwork: image.PixelMap | undefined = undefined;

  @State private cardFocused: boolean = false;
  @State private closeFocused: boolean = false;

  onRestore: () => void = () => {
    playerSessionStore.restoreToFullscreen();
  };

  onStop: () => void = () => {
    void playerSessionStore.stopFromMiniPlayer();
  };

  private cardWidth(): number {
    return isTvMetrics() ? tv(420) : 284;
  }

  private cardHeight(): number {
    return isTvMetrics() ? tv(132) : 84;
  }

  private previewWidth(): number {
    return isTvMetrics() ? tv(176) : 112;
  }

  private cardRadius(): number {
    return isTvMetrics() ? tv(14) : 12;
  }

  private progressPct(): string {
    const ratio: number = miniPlayerProgressRatio(this.positionMs, this.durationMs);
    return String(Math.round(ratio * 1000) / 10) + '%';
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      // Main focusable card / hit-target that restores fullscreen playback.
      Row({ space: 0 }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.artwork !== undefined) {
            Image(this.artwork)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
          } else {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor(toResourceColorWithAlpha(MINI_BG, 1))
          }

          if (playerSessionStore.getActiveController() !== null) {
            XComponent({
              id: 'playarr-mini-player-surface',
              type: XComponentType.SURFACE,
              controller: playerSessionStore.getActiveController()!.surfaceController,
            })
              .width('100%')
              .height('100%')
              .hitTestBehavior(HitTestMode.None)
          }
        }
        .width(this.previewWidth())
        .height('100%')
        .clip(true)

        Column({ space: isTvMetrics() ? tv(6) : 4 }) {
          Text(this.title.length > 0 ? this.title : t('components.player.surface.upNext', 'Now playing'))
            .fontFamily(nunitoAt(700, isTvMetrics() ? tv(14) : 12))
            .fontSize(isTvMetrics() ? tv(14) : 12)
            .lineHeight(webLineHeight(isTvMetrics() ? tv(14) : 12))
            .halfLeading(true)
            .fontWeight(FontWeight.Bold)
            .fontColor(toResourceColor(MINI_INK))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Text(formatMiniPlayerTime(this.positionMs, this.durationMs))
            .fontFamily(nunitoAt(400, isTvMetrics() ? tv(11) : 10))
            .fontFeature('"tnum" 1')
            .fontSize(isTvMetrics() ? tv(11) : 10)
            .lineHeight(webLineHeight(isTvMetrics() ? tv(11) : 10))
            .halfLeading(true)
            .fontColor(toResourceColorWithAlpha(MINI_INK, 0.8))
            .maxLines(1)
            .width('100%')

          // Progress track matching web `.mini-player-track`.
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width('100%')
              .height(isTvMetrics() ? tv(3) : 3)
              .borderRadius(999)
              .backgroundColor(toResourceColorWithAlpha(MINI_INK, 0.2))
            Row()
              .width(this.progressPct())
              .height(isTvMetrics() ? tv(3) : 3)
              .borderRadius(999)
              .backgroundColor(toResourceColor(BRAND_PINK))
          }
          .width('100%')
          .height(isTvMetrics() ? tv(3) : 3)
        }
        .layoutWeight(1)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Start)
        .padding({
          left: isTvMetrics() ? tv(14) : 10,
          right: isTvMetrics() ? tv(48) : 40,
        })
      }
      .width(this.cardWidth())
      .height(this.cardHeight())
      .borderRadius(this.cardRadius())
      .clip(true)
      .backgroundColor(toResourceColorWithAlpha(MINI_BG, 0.92))
      .border({
        width: this.cardFocused ? (isTvMetrics() ? 3 : 2) : 1,
        color: this.cardFocused
          ? toResourceColor(MINI_INK)
          : toResourceColorWithAlpha(MINI_INK, 0.22),
      })
      .shadow({
        radius: isTvMetrics() ? tv(28) : 18,
        color: this.cardFocused
          ? toResourceColorWithAlpha(BRAND_PINK, 0.35)
          : toResourceColorWithAlpha(MINI_BG, 0.55),
        offsetY: isTvMetrics() ? tv(10) : 6,
      })
      .focusable(true)
      .accessibilityText(t('components.player.surface.maximiseButtonAriaLabel', 'Restore player'))
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityGroup(true)
      .onFocus(() => {
        this.cardFocused = true;
      })
      .onBlur(() => {
        this.cardFocused = false;
      })
      .onClick(() => {
        this.onRestore();
      })

      // Top-right actions: Close (`x`) beside the subtle maximise indicator.
      Row({ space: isTvMetrics() ? tv(8) : 6 }) {
        Stack({ alignContent: Alignment.Center }) {
          Image($r('app.media.player_close'))
            .width(isTvMetrics() ? tv(12) : 11)
            .height(isTvMetrics() ? tv(12) : 11)
            .objectFit(ImageFit.Contain)
        }
        .width(isTvMetrics() ? tv(26) : 24)
        .height(isTvMetrics() ? tv(26) : 24)
        .borderRadius(isTvMetrics() ? tv(13) : 12)
        .backgroundColor(this.closeFocused ? toResourceColor(BRAND_PINK) : toResourceColorWithAlpha(MINI_BG, 0.68))
        .border({
          width: 1,
          color: this.closeFocused ? toResourceColor(MINI_INK) : toResourceColorWithAlpha(MINI_INK, 0.28),
        })
        .focusable(true)
        .accessibilityText(t('components.player.surface.closeButtonAriaLabel', 'Close player'))
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityGroup(true)
        .onFocus(() => {
          this.closeFocused = true;
        })
        .onBlur(() => {
          this.closeFocused = false;
        })
        .onClick(() => {
          this.onStop();
        })

        Stack({ alignContent: Alignment.Center }) {
          Image($r('app.media.player_fullscreen'))
            .width(isTvMetrics() ? tv(12) : 11)
            .height(isTvMetrics() ? tv(12) : 11)
            .objectFit(ImageFit.Contain)
        }
        .width(isTvMetrics() ? tv(26) : 24)
        .height(isTvMetrics() ? tv(26) : 24)
        .borderRadius(isTvMetrics() ? tv(13) : 12)
        .backgroundColor(this.cardFocused ? toResourceColor(MINI_INK) : toResourceColorWithAlpha(MINI_INK, 0.14))
        .hitTestBehavior(HitTestMode.None)
      }
      .margin({
        top: isTvMetrics() ? tv(10) : 8,
        right: isTvMetrics() ? tv(10) : 8,
      })
    }
    .margin({
      right: isTvMetrics() ? tv(32) : 12,
      bottom: isTvMetrics() ? tv(28) : 72,
    })
  }
}
