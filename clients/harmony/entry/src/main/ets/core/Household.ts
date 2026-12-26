// core/Household.ts
//
// Pure, Linux-testable household state helpers matching Web, Android, and Apple.
// No ArkUI, no @kit./@ohos. imports.

export interface HouseholdStatusSnapshot {
  restricted: boolean;
  state: string;
  remaining_seconds?: number | null;
  window_ends_at?: string | null;
  next_start_at?: string | null;
  resets_at?: string | null;
  daily_budget_minutes?: number | null;
  timezone?: string | null;
  max_rating?: string | null;
  guardian_for?: string[];
}

export type HouseholdBlockKind = "outside_schedule" | "budget_exhausted";

export interface HouseholdBlockState {
  kind: HouseholdBlockKind;
  until: string | null;
}

export interface HouseholdApprovalBody {
  kind: string;
  subject: string;
  note?: string;
}

/** The block to show, or `null` when the profile may watch now. */
export function householdBlockFromStatus(
  status: HouseholdStatusSnapshot | null | undefined
): HouseholdBlockState | null {
  if (!status) {
    return null;
  }
  if (status.state === "outside_schedule") {
    const nextStart = typeof status.next_start_at === "string" ? status.next_start_at : null;
    const block: HouseholdBlockState = { kind: "outside_schedule", until: nextStart };
    return block;
  }
  if (status.state === "budget_exhausted") {
    const resetsAt = typeof status.resets_at === "string" ? status.resets_at : null;
    const block: HouseholdBlockState = { kind: "budget_exhausted", until: resetsAt };
    return block;
  }
  return null;
}

/** Whole minutes left at any distance: the nearer of the daily budget and the schedule window. */
export function householdMinutesLeft(
  status: HouseholdStatusSnapshot | null | undefined,
  nowMs: number
): number | null {
  if (!status || status.state !== "allowed") {
    return null;
  }
  const candidates: number[] = [];
  if (typeof status.remaining_seconds === "number" && Number.isFinite(status.remaining_seconds)) {
    candidates.push(status.remaining_seconds / 60);
  }
  if (typeof status.window_ends_at === "string" && status.window_ends_at.length > 0) {
    const endMs = Date.parse(status.window_ends_at);
    if (Number.isFinite(endMs)) {
      candidates.push((endMs - nowMs) / 60000);
    }
  }
  if (candidates.length === 0) {
    return null;
  }
  let nearest = candidates[0];
  for (let i = 1; i < candidates.length; i += 1) {
    if (candidates[i] < nearest) {
      nearest = candidates[i];
    }
  }
  const rounded = Math.ceil(nearest);
  return rounded < 0 ? 0 : rounded;
}

/** Whole minutes of watch time left in the last hour (<= 60 min), else `null`. */
export function householdRemainingMinutes(
  status: HouseholdStatusSnapshot | null | undefined,
  nowMs: number
): number | null {
  const minutes = householdMinutesLeft(status, nowMs);
  if (minutes === null || minutes > 60) {
    return null;
  }
  return minutes;
}

/** Approval subject to send when requesting more time for a block. */
export function householdApprovalSubject(kind: HouseholdBlockKind): "schedule" | "budget" {
  return kind === "outside_schedule" ? "schedule" : "budget";
}

export function householdBlockTitle(kind: HouseholdBlockKind): string {
  return kind === "outside_schedule" ? "Not available right now" : "That's all for today";
}

export function householdBlockDescription(block: HouseholdBlockState, formattedUntil: string | null): string {
  if (block.kind === "outside_schedule") {
    if (formattedUntil !== null && formattedUntil.length > 0) {
      return "This profile can watch again at " + formattedUntil + ".";
    }
    return "This profile can't watch at this time.";
  }
  if (formattedUntil !== null && formattedUntil.length > 0) {
    return "Today's watch time is used up. It resets at " + formattedUntil + ".";
  }
  return "Today's watch time is used up.";
}

/** The local date and time a block ends, or `null` when the server sent none or an invalid one. */
export function formatHouseholdUntil(iso: string | null, language: string): string | null {
  if (iso === null || iso.length === 0) {
    return null;
  }
  const date = new Date(iso);
  if (!Number.isFinite(date.getTime())) {
    return null;
  }
  return new Intl.DateTimeFormat(language === "en" ? "en-GB" : language, {
    weekday: "short", day: "numeric", month: "long", hour: "2-digit", minute: "2-digit",
  }).format(date);
}

/** Routes where the viewer picks or signs in to another profile (`navigation/Routes.ets` names). */
const PROFILE_CHOICE_ROUTES: string[] = ["Profiles", "Pairing", "ServerSetup"];

/** Whether the household screens may cover `topRoute`: never the way out of a block, and nothing before the first page. */
export function householdAppliesToRoute(topRoute: string): boolean {
  return topRoute.length > 0 && PROFILE_CHOICE_ROUTES.indexOf(topRoute) === -1;
}

export function householdRemainingLabel(minutes: number): string {
  return String(minutes) + " min left";
}
