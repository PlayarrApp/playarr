import assert from "node:assert/strict";
import test from "node:test";
import {
  householdApprovalSubject,
  householdBlockDescription,
  householdBlockFromStatus,
  householdBlockTitle,
  householdRemainingLabel,
  householdRemainingMinutes,
} from "../entry/src/main/ets/core/Household.ts";

test("householdBlockFromStatus maps schedule and budget blocks", () => {
  const schedule = householdBlockFromStatus({
    restricted: true,
    state: "outside_schedule",
    next_start_at: "2026-01-01T18:00:00Z",
  });
  assert.deepEqual(schedule, {
    kind: "outside_schedule",
    until: "2026-01-01T18:00:00Z",
  });
  assert.equal(householdApprovalSubject(schedule.kind), "schedule");

  const budget = householdBlockFromStatus({
    restricted: true,
    state: "budget_exhausted",
    resets_at: "2026-01-02T00:00:00Z",
  });
  assert.deepEqual(budget, {
    kind: "budget_exhausted",
    until: "2026-01-02T00:00:00Z",
  });
  assert.equal(householdApprovalSubject(budget.kind), "budget");

  assert.equal(householdBlockFromStatus({ restricted: false, state: "allowed" }), null);
  assert.equal(householdBlockFromStatus(null), null);
});

test("householdRemainingMinutes picks nearer limit within last hour", () => {
  const nowMs = Date.parse("2026-01-01T12:00:00Z");
  assert.equal(
    householdRemainingMinutes(
      {
        restricted: true,
        state: "allowed",
        remaining_seconds: 1200,
        window_ends_at: "2026-01-01T12:45:00Z",
      },
      nowMs
    ),
    20
  );
  assert.equal(
    householdRemainingMinutes(
      {
        restricted: true,
        state: "allowed",
        remaining_seconds: 3600,
        window_ends_at: "2026-01-01T12:15:00Z",
      },
      nowMs
    ),
    15
  );
  assert.equal(
    householdRemainingMinutes(
      {
        restricted: true,
        state: "allowed",
        remaining_seconds: 7200,
      },
      nowMs
    ),
    null
  );
});

test("household copy helpers match shared wording", () => {
  assert.equal(householdBlockTitle("outside_schedule"), "Not available right now");
  assert.equal(householdBlockTitle("budget_exhausted"), "That's all for today");
  assert.equal(
    householdBlockDescription({ kind: "outside_schedule", until: null }, null),
    "This profile can't watch at this time."
  );
  assert.equal(
    householdBlockDescription({ kind: "budget_exhausted", until: null }, "00:00"),
    "Today's watch time is used up. It resets at 00:00."
  );
  assert.equal(householdRemainingLabel(12), "12 min left");
});
