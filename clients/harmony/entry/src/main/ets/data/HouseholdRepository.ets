/**
 * Thin `data/` pass-through for household status and guardian approval
 * requests. Mirrors `data/SystemRepository.ets` and `data/ProfileRepository.ets`.
 */

import { getPlayarrClient } from '../AppContainer';
import { ApiResult } from '../net/ApiResult';
import { householdApprovalsUrl, householdStatusUrl } from '../core/Endpoints.ts';
import { HouseholdApprovalBody, HouseholdStatusSnapshot } from '../core/Household.ts';

export interface HouseholdApprovalResponse {
  id: string;
  status: string;
}

export function getHouseholdStatus(): Promise<ApiResult<HouseholdStatusSnapshot>> {
  return getPlayarrClient().getJson<HouseholdStatusSnapshot>(householdStatusUrl());
}

export function createHouseholdApproval(subject: string): Promise<ApiResult<HouseholdApprovalResponse>> {
  const body: HouseholdApprovalBody = {
    kind: 'time',
    subject: subject,
  };
  return getPlayarrClient().postJson<HouseholdApprovalBody, HouseholdApprovalResponse>(
    householdApprovalsUrl(),
    body
  );
}
