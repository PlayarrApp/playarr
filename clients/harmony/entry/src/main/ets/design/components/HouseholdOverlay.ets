/**
 * Full-screen household blocked view and "N min left" warning badge for
 * HarmonyOS NEXT. Matches Web, Android, Apple, Fire TV, and Roku copy.
 */

import { Radii, Spacing } from '../../core/Tokens';
import {
  HouseholdBlockState,
  formatHouseholdUntil,
  householdApprovalSubject,
  householdBlockDescription,
  householdBlockTitle,
  householdRemainingLabel,
} from '../../core/Household';
import { currentLanguage } from '../../core/Language';
import { activeColors, toResourceColor } from '../Theme';
import { nunito } from '../Typography';
import { ApiResult } from '../../net/ApiResult';
import { createHouseholdApproval, HouseholdApprovalResponse } from '../../data/HouseholdRepository';

@Component
export struct HouseholdBlockedOverlay {
  @Prop blockKind: string = 'outside_schedule';
  @Prop blockUntil: string = '';
  onSwitchProfile: () => void = () => {};
  @State private requestState: string = 'idle';

  private currentBlock(): HouseholdBlockState {
    const kind = this.blockKind === 'budget_exhausted' ? 'budget_exhausted' : 'outside_schedule';
    const until = this.blockUntil.length > 0 ? this.blockUntil : null;
    const block: HouseholdBlockState = { kind: kind, until: until };
    return block;
  }

  private async askGuardian(): Promise<void> {
    if (this.requestState === 'sending' || this.requestState === 'sent') {
      return;
    }
    this.requestState = 'sending';
    const block = this.currentBlock();
    const res: ApiResult<HouseholdApprovalResponse> = await createHouseholdApproval(householdApprovalSubject(block.kind));
    if (res.kind === 'ok') {
      this.requestState = 'sent';
    } else {
      this.requestState = 'error';
    }
  }

  build() {
    Column({ space: Spacing.md }) {
      Text(householdBlockTitle(this.currentBlock().kind))
        .fontFamily(nunito(700))
        .fontSize(22)
        .fontColor(toResourceColor(activeColors().ink))
        .textAlign(TextAlign.Center)
      Text(householdBlockDescription(this.currentBlock(), formatHouseholdUntil(this.currentBlock().until, currentLanguage())))
        .fontFamily(nunito(400))
        .fontSize(14)
        .fontColor(toResourceColor(activeColors().inkMuted))
        .textAlign(TextAlign.Center)
      Row({ space: Spacing.md }) {
        Button('Ask a guardian for more time')
          .enabled(this.requestState !== 'sending' && this.requestState !== 'sent')
          .fontFamily(nunito(600))
          .fontSize(14)
          .fontColor(toResourceColor(activeColors().ink))
          .backgroundColor(Color.Transparent)
          .borderWidth(1)
          .borderColor(toResourceColor(activeColors().ink))
          .borderRadius(Radii.pillFull)
          .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.sm, bottom: Spacing.sm })
          .onClick(() => {
            void this.askGuardian();
          })
        Button('Switch profile')
          .fontFamily(nunito(600))
          .fontSize(14)
          .fontColor(toResourceColor(activeColors().ink))
          .backgroundColor(Color.Transparent)
          .borderWidth(1)
          .borderColor(toResourceColor(activeColors().ink))
          .borderRadius(Radii.pillFull)
          .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.sm, bottom: Spacing.sm })
          .onClick(() => {
            this.onSwitchProfile();
          })
      }
      if (this.requestState === 'sent') {
        Text('Request sent. A guardian can approve it on their profile.')
          .fontFamily(nunito(400))
          .fontSize(12)
          .fontColor(toResourceColor(activeColors().inkMuted))
          .textAlign(TextAlign.Center)
      } else if (this.requestState === 'error') {
        Text("Couldn't send the request. Try again.")
          .fontFamily(nunito(400))
          .fontSize(12)
          .fontColor(toResourceColor(activeColors().accent))
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .padding(Spacing.xl)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(toResourceColor(activeColors().bg))
  }
}

@Component
export struct HouseholdRemainingBadge {
  @Prop minutes: number = 0;

  build() {
    Text(householdRemainingLabel(this.minutes))
      .fontFamily(nunito(600))
      .fontSize(12)
      .fontColor(toResourceColor(activeColors().ink))
      .padding({ left: Spacing.md, right: Spacing.md, top: Spacing.xs, bottom: Spacing.xs })
      .backgroundColor(toResourceColor(activeColors().surfaceStrong))
      .borderRadius(Radii.pillFull)
      .borderWidth(1)
      .borderColor(toResourceColor(activeColors().line))
  }
}
