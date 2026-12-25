import type {ResumeOption, ResumeOptionKind, ResumePlan} from '@playarr-tv/api-client';
import type {TranslationKey} from '../i18n/translations';

/** True when Home must show the series as a stacked card and ask there (the web's `isStackedPlan`). */
export function isStackedPlan(plan: ResumePlan | undefined): plan is ResumePlan {
  return plan !== undefined && plan.needs_choice && plan.options.length > 1;
}

/** Label key for the series detail's primary button, from the server's plan. */
export function resumeButtonLabelKey(plan: ResumePlan): TranslationKey {
  switch (plan.action) {
    case 'start':
      return 'pages.workDetail.startSeries';
    case 'restart':
      return 'pages.workDetail.watchAgain';
    default:
      return 'pages.workDetail.resumeSeries';
  }
}

/** Short caption key saying why an option is offered in the chooser. */
export function resumeOptionCaptionKey(kind: ResumeOptionKind): TranslationKey {
  switch (kind) {
    case 'unfinished':
      return 'components.resumeChooser.unfinished';
    case 'missed_episode':
      return 'components.resumeChooser.missedEpisode';
    case 'continue_from_last_watched':
      return 'components.resumeChooser.continueFromLast';
    case 'next_in_series':
      return 'components.resumeChooser.nextInSeries';
    default:
      return 'components.resumeChooser.startOver';
  }
}

/** Single-line option label for a Fire TV chooser row. */
export function formatResumeOptionLabel(caption: string, option: Pick<ResumeOption, 'kind' | 'label' | 'title' | 'progress_percent'>): string {
  const episode = option.title ? `${option.label} · ${option.title}` : option.label;
  const progress = option.kind === 'unfinished' && option.progress_percent > 0 ? ` (${option.progress_percent}%)` : '';
  return `${caption}: ${episode}${progress}`;
}
