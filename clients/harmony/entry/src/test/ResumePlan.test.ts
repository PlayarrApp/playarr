// entry/src/test/ResumePlan.test.ts
//
// Plain node:test / node:assert checks for core/ResumePlan.ts chooser/stacking
// rules and the playback resume-plans endpoint.

import { describe, it } from 'node:test';
import assert from 'node:assert/strict';

import {
  isStackedPlan,
  needsResumeChoice,
  resumeButtonLabel,
  resumeKicker,
  resumeOptionCaption,
  resumeOptionTitle,
  resumeTargetFile,
} from '../main/ets/core/ResumePlan';
import { playbackResumePlansUrl } from '../main/ets/core/Endpoints';
import type { ResumeOption, ResumePlan } from '../main/ets/core/Types/ResumePlan';

function makeOption(overrides: Partial<ResumeOption> = {}): ResumeOption {
  return {
    kind: 'unfinished',
    episode_id: 'ep-1',
    media_file_id: 'mf-1',
    season_number: 1,
    episode_number: 2,
    label: 'S01E02',
    title: 'Sample Episode 2',
    position_ms: 600000,
    duration_ms: 1800000,
    progress_percent: 33,
    ...overrides,
  };
}

function makePlan(overrides: Partial<ResumePlan> = {}): ResumePlan {
  return {
    series_work_id: 'series-1',
    action: 'resume',
    reason: 'choice_required',
    needs_choice: true,
    options: [
      makeOption(),
      makeOption({
        kind: 'next_in_series',
        episode_id: 'ep-2',
        media_file_id: 'mf-2',
        episode_number: 3,
        label: 'S01E03',
        title: null,
        position_ms: 0,
        progress_percent: 0,
      }),
    ],
    target: makeOption(),
    ...overrides,
  };
}

describe('harmony ResumePlan helpers', () => {
  it('returns the resume-plans endpoint path', () => {
    assert.equal(playbackResumePlansUrl(), '/api/v1/playback/resume-plans');
  });

  it('labels primary action from server plan', () => {
    assert.equal(resumeButtonLabel(makePlan({ action: 'start' })), 'Start');
    assert.equal(resumeButtonLabel(makePlan({ action: 'resume' })), 'Resume');
    assert.equal(resumeButtonLabel(makePlan({ action: 'restart' })), 'Watch again');
  });

  it('formats kicker and resolves target file', () => {
    assert.equal(resumeKicker(makePlan()), 'S01 · E02');
    assert.equal(resumeKicker(makePlan({ target: makeOption({ episode_number_end: 3 }) })), 'S01 · E02-E03');
    assert.equal(resumeKicker(makePlan({ target: null })), '');
    assert.equal(resumeTargetFile(makePlan()), 'mf-1');
    assert.equal(resumeTargetFile(makePlan({ target: null })), null);
  });

  it('detects when a chooser prompt or stacked card is required', () => {
    assert.equal(needsResumeChoice(null), false);
    assert.equal(needsResumeChoice(makePlan({ needs_choice: false })), false);
    assert.equal(needsResumeChoice(makePlan({ options: [makeOption()] })), false);
    assert.equal(needsResumeChoice(makePlan()), true);

    assert.equal(isStackedPlan(undefined), false);
    assert.equal(isStackedPlan(makePlan({ needs_choice: false })), false);
    assert.equal(isStackedPlan(makePlan({ options: [makeOption()] })), false);
    assert.equal(isStackedPlan(makePlan()), true);
  });

  it('formats option captions and display titles', () => {
    assert.equal(resumeOptionCaption('unfinished'), 'Unfinished');
    assert.equal(resumeOptionCaption('missed_episode'), 'Skipped earlier');
    assert.equal(resumeOptionCaption('continue_from_last_watched'), 'Continue rewatch');
    assert.equal(resumeOptionCaption('next_in_series'), 'Next in series');
    assert.equal(resumeOptionCaption('start_over'), 'Start over');
    assert.equal(resumeOptionTitle(makeOption()), 'S01E02 · Sample Episode 2 (33%)');
    assert.equal(resumeOptionTitle(makeOption({ kind: 'next_in_series', title: null, progress_percent: 0 })), 'S01E02');
  });
});
