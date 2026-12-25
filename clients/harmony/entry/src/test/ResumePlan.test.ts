// entry/src/test/ResumePlan.test.ts
//
// Plain node:test / node:assert checks for core/ResumePlan.ts stacking rules
// and the playback resume-plans endpoint.

import { describe, it } from 'node:test';
import assert from 'node:assert/strict';

import { isStackedPlan } from '../main/ets/core/ResumePlan.ts';
import { playbackResumePlansUrl } from '../main/ets/core/Endpoints.ts';
import type { ResumeOption, ResumePlan } from '../main/ets/core/Types/ResumePlan.ts';

function option(episodeId: string, label: string): ResumeOption {
  return {
    kind: 'unfinished',
    episode_id: episodeId,
    media_file_id: 'file-' + episodeId,
    season_number: 1,
    episode_number: 1,
    label: label,
    position_ms: 1000,
    duration_ms: 10000,
    progress_percent: 10,
  };
}

describe('ResumePlan stacking', () => {
  it('returns the resume-plans endpoint path', () => {
    assert.equal(playbackResumePlansUrl(), '/api/v1/playback/resume-plans');
  });

  it('stacks only when needs_choice is true and more than one option exists', () => {
    assert.equal(isStackedPlan(undefined), false);

    const singleOption: ResumePlan = {
      series_work_id: 'series-1',
      action: 'resume',
      reason: 'single',
      needs_choice: true,
      options: [option('ep-1', 'S01E01')],
    };
    assert.equal(isStackedPlan(singleOption), false);

    const noChoice: ResumePlan = {
      series_work_id: 'series-1',
      action: 'resume',
      reason: 'auto',
      needs_choice: false,
      options: [option('ep-1', 'S01E01'), option('ep-2', 'S01E02')],
    };
    assert.equal(isStackedPlan(noChoice), false);

    const stacked: ResumePlan = {
      series_work_id: 'series-1',
      action: 'resume',
      reason: 'ambiguous',
      needs_choice: true,
      options: [option('ep-1', 'S01E01'), option('ep-2', 'S01E02')],
    };
    assert.equal(isStackedPlan(stacked), true);
  });
});
