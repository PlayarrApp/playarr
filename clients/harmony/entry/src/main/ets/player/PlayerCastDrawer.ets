/**
 * The player's Cast ("Play on another device") picker: reuses the shared
 * right-hand `Drawer` and `ActionList` so D-pad focus and styling match
 * `PlayerQualityDrawer`, `PlayerTracksDrawer`, and `PlayerInfoDrawer`.
 *
 * Shows honest states for loading, empty targets, unavailable runtime/offline
 * playback, pairing verification codes, waiting, active cast session, and errors.
 */

import { nunitoAt, webLineHeight } from '../design/Typography';
import { Drawer } from '../design/components/Drawer';
import { ActionList } from '../design/components/ActionList';
import type { ActionItem } from '../design/components/ActionList';
import { activeColors, toResourceColor } from '../design/Theme';
import { tv } from '../design/Metrics';
import type { CastState, RemoteTarget } from '../core/Cast.ts';
import { t } from '../core/Language';

const BODY_SIZE: number = 14;
const CODE_SIZE: number = 28;
const SECTION_GAP: number = 16;

const ACTION_STOP: string = '__cast_stop__';
const ACTION_RETRY: string = '__cast_retry__';
const ACTION_CLOSE: string = '__cast_close__';

@Component
export struct PlayerCastDrawer {
  @Prop castState: CastState = {
    kind: 'idle',
    targets: [],
    selfDeviceId: null,
    selectedTarget: null,
    activeHandoffId: null,
    verificationCode: null,
    errorReason: null,
    errorMessage: '',
  };
  onPickTarget: (target: RemoteTarget) => void = () => {};
  onRetry: () => void = () => {};
  onStopCast: () => void = () => {};
  onClose: () => void = () => {};

  private targetById(id: string): RemoteTarget | null {
    for (let i = 0; i < this.castState.targets.length; i = i + 1) {
      if (this.castState.targets[i].device_id === id) {
        return this.castState.targets[i];
      }
    }
    return null;
  }

  private targetActions(): ActionItem[] {
    const items: ActionItem[] = [];
    for (let i = 0; i < this.castState.targets.length; i = i + 1) {
      const target = this.castState.targets[i];
      items.push({
        id: target.device_id,
        glyph: '',
        label: target.name + ' (' + target.platform + ')',
      });
    }
    return items;
  }

  private targetName(): string {
    return this.castState.selectedTarget !== null ? this.castState.selectedTarget.name : '';
  }

  private statusText(): string {
    if (this.castState.kind === 'loading') {
      return t('remote.playOn.loading', 'Looking for devices...');
    }
    if (this.castState.kind === 'unavailable') {
      return this.castState.errorMessage.length > 0
        ? this.castState.errorMessage
        : t('remote.playOn.unavailable', 'Casting is not available on this device right now.');
    }
    if (this.castState.kind === 'offering') {
      return t('remote.playOn.offering', 'Sending playback to {{name}}...').replace('{{name}}', this.targetName());
    }
    if (this.castState.kind === 'pairing') {
      return t('remote.playOn.pairing', 'Approve this device on {{name}} using code {{code}}.')
        .replace('{{name}}', this.targetName())
        .replace('{{code}}', this.castState.verificationCode !== null ? this.castState.verificationCode : '');
    }
    if (this.castState.kind === 'waiting') {
      return t('remote.playOn.waiting', 'Waiting for {{name}} to start playback...').replace('{{name}}', this.targetName());
    }
    if (this.castState.kind === 'connected') {
      return t('remote.playOn.done', 'Playing on {{name}}.').replace('{{name}}', this.targetName());
    }
    if (this.castState.kind === 'error') {
      return this.castState.errorMessage.length > 0
        ? this.castState.errorMessage
        : t('remote.playOn.unknown', 'Could not send playback to that device.');
    }
    return t('remote.playOn.none', 'No other devices are available right now.');
  }

  private handleChoose(id: string): void {
    if (id === ACTION_STOP) {
      this.onStopCast();
      return;
    }
    if (id === ACTION_RETRY) {
      this.onRetry();
      return;
    }
    if (id === ACTION_CLOSE) {
      this.onClose();
      return;
    }
    const target = this.targetById(id);
    if (target !== null) {
      this.onPickTarget(target);
    }
  }

  @Builder
  private castBody(): void {
    Column({ space: tv(SECTION_GAP) }) {
      if (this.castState.kind === 'choose' && this.castState.targets.length > 0) {
        ActionList({
          actions: this.targetActions(),
          onChoose: (id: string): void => {
            this.handleChoose(id);
          },
        })
      } else {
        Text(this.statusText())
          .fontFamily(nunitoAt(400, tv(BODY_SIZE)))
          .fontSize(tv(BODY_SIZE))
          .lineHeight(webLineHeight(tv(BODY_SIZE)))
          .halfLeading(true)
          .fontColor(toResourceColor(activeColors().inkSoft))
          .width('100%')
        if (this.castState.kind === 'pairing' && this.castState.verificationCode !== null) {
          Text(this.castState.verificationCode)
            .fontFamily(nunitoAt(700, tv(CODE_SIZE)))
            .fontSize(tv(CODE_SIZE))
            .lineHeight(webLineHeight(tv(CODE_SIZE)))
            .halfLeading(true)
            .fontWeight(FontWeight.Bold)
            .fontColor(toResourceColor(activeColors().ink))
            .width('100%')
        }
        if (this.castState.kind === 'connected') {
          ActionList({
            actions: [
              { id: ACTION_STOP, glyph: '', label: t('remote.playOn.stop', 'Stop casting') },
              { id: ACTION_CLOSE, glyph: '', label: t('remote.playOn.close', 'Close') },
            ],
            onChoose: (id: string): void => {
              this.handleChoose(id);
            },
          })
        } else if (this.castState.kind === 'error' || this.castState.kind === 'choose') {
          ActionList({
            actions: [
              { id: ACTION_RETRY, glyph: '', label: t('remote.playOn.retry', 'Refresh devices') },
              { id: ACTION_CLOSE, glyph: '', label: t('remote.playOn.close', 'Close') },
            ],
            onChoose: (id: string): void => {
              this.handleChoose(id);
            },
          })
        } else if (this.castState.kind === 'unavailable') {
          ActionList({
            actions: [
              { id: ACTION_CLOSE, glyph: '', label: t('remote.playOn.close', 'Close') },
            ],
            onChoose: (id: string): void => {
              this.handleChoose(id);
            },
          })
        }
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  build() {
    Drawer({
      kicker: t('pages.workDetail.playbackButtonLabel', 'Playback'),
      title: t('remote.playOn.title', 'Play on another device'),
      onClose: (): void => {
        this.onClose();
      },
      body: (): void => {
        this.castBody();
      },
    })
  }
}
