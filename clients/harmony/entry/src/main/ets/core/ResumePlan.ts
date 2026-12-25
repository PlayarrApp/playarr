/** The series detail's primary button and kicker from the server's resume plan (web `resumeButtonLabelKey`, `pages.workDetail`). Shared by every layout. */

import type { ResumeOption, ResumePlan } from './Types/ResumePlan';

/** The primary button's label: "Start" for a series not begun, "Watch again" once finished, "Resume" otherwise. */
export function resumeButtonLabel(plan: ResumePlan): string {
  if (plan.action === 'start') {
    return 'Start';
  }
  return plan.action === 'restart' ? 'Watch again' : 'Resume';
}

function two(n: number): string {
  return n < 10 ? '0' + n.toString() : n.toString();
}

/** The pink kicker over the title: "S01 · E01" (a multi-episode file reads "S01 · E01-E02"); empty without a target. */
export function resumeKicker(plan: ResumePlan): string {
  const target = plan.target;
  if (target === undefined || target === null) {
    return '';
  }
  let episode = 'E' + two(target.episode_number);
  if (target.episode_number_end !== undefined && target.episode_number_end !== null) {
    episode = episode + '-E' + two(target.episode_number_end);
  }
  return 'S' + two(target.season_number) + ' · ' + episode;
}

/** The media file the primary button plays, or null without a target. */
export function resumeTargetFile(plan: ResumePlan): string | null {
  const target = plan.target;
  return target === undefined || target === null ? null : target.media_file_id;
}

/** True when the viewer must choose among multiple resume options before starting playback. */
export function needsResumeChoice(plan: ResumePlan | null): boolean {
  return plan !== null && plan.needs_choice && plan.options.length > 1;
}

/** `true` when the series has multiple resume options that warrant a stacked Continue Watching card. */
export function isStackedPlan(plan: ResumePlan | undefined): boolean {
  return plan !== undefined && plan.needs_choice && plan.options.length > 1;
}

/** Short caption saying why an option is offered in the resume chooser. */
export function resumeOptionCaption(kind: string): string {
  if (kind === 'unfinished') {
    return 'Unfinished';
  }
  if (kind === 'missed_episode') {
    return 'Skipped earlier';
  }
  if (kind === 'continue_from_last_watched') {
    return 'Continue rewatch';
  }
  if (kind === 'next_in_series') {
    return 'Next in series';
  }
  return 'Start over';
}

/** Display title for one option in the resume chooser. */
export function resumeOptionTitle(option: ResumeOption): string {
  const base = option.title !== undefined && option.title !== null && option.title.length > 0
    ? option.label + ' · ' + option.title
    : option.label;
  if (option.kind === 'unfinished' && option.progress_percent > 0) {
    return base + ' (' + option.progress_percent.toString() + '%)';
  }
  return base;
}
