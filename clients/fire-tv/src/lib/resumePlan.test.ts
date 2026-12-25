import type {ResumePlan} from '@playarr-tv/api-client';
import {formatResumeOptionLabel, isStackedPlan, resumeButtonLabelKey, resumeOptionCaptionKey} from './resumePlan';

function makePlan(overrides: Partial<ResumePlan> = {}): ResumePlan {
  return {
    series_work_id: 'series-1',
    action: 'resume',
    reason: 'choice_required',
    needs_choice: true,
    ask_reasons: ['multiple_unfinished'],
    target: {
      kind: 'unfinished',
      episode_id: 'ep-1',
      media_file_id: 'mf-1',
      season_number: 1,
      episode_number: 2,
      label: 'S01E02',
      title: 'Sample Episode 2',
      position_ms: 600_000,
      duration_ms: 1_800_000,
      progress_percent: 33,
    },
    options: [
      {
        kind: 'unfinished',
        episode_id: 'ep-1',
        media_file_id: 'mf-1',
        season_number: 1,
        episode_number: 2,
        label: 'S01E02',
        title: 'Sample Episode 2',
        position_ms: 600_000,
        duration_ms: 1_800_000,
        progress_percent: 33,
      },
      {
        kind: 'next_in_series',
        episode_id: 'ep-2',
        media_file_id: 'mf-2',
        season_number: 1,
        episode_number: 3,
        label: 'S01E03',
        title: null,
        position_ms: 0,
        duration_ms: 1_800_000,
        progress_percent: 0,
      },
    ],
    ...overrides,
  };
}

describe('fire-tv resumePlan helpers', () => {
  it('treats only needs_choice plans with multiple options as stacked', () => {
    expect(isStackedPlan(undefined)).toBe(false);
    expect(isStackedPlan(makePlan({needs_choice: false}))).toBe(false);
    expect(isStackedPlan(makePlan({options: [makePlan().options[0]!]}))).toBe(false);
    expect(isStackedPlan(makePlan())).toBe(true);
  });

  it('maps plan actions to button label keys', () => {
    expect(resumeButtonLabelKey(makePlan({action: 'start'}))).toBe('pages.workDetail.startSeries');
    expect(resumeButtonLabelKey(makePlan({action: 'resume'}))).toBe('pages.workDetail.resumeSeries');
    expect(resumeButtonLabelKey(makePlan({action: 'restart'}))).toBe('pages.workDetail.watchAgain');
  });

  it('maps option kinds to caption keys', () => {
    expect(resumeOptionCaptionKey('unfinished')).toBe('components.resumeChooser.unfinished');
    expect(resumeOptionCaptionKey('missed_episode')).toBe('components.resumeChooser.missedEpisode');
    expect(resumeOptionCaptionKey('continue_from_last_watched')).toBe('components.resumeChooser.continueFromLast');
    expect(resumeOptionCaptionKey('next_in_series')).toBe('components.resumeChooser.nextInSeries');
    expect(resumeOptionCaptionKey('start_over')).toBe('components.resumeChooser.startOver');
  });

  it('formats chooser option labels with optional title and unfinished progress', () => {
    const plan = makePlan();
    expect(formatResumeOptionLabel('Unfinished', plan.options[0]!)).toBe('Unfinished: S01E02 · Sample Episode 2 (33%)');
    expect(formatResumeOptionLabel('Next in series', plan.options[1]!)).toBe('Next in series: S01E03');
  });
});
