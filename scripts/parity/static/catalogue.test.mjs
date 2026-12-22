import assert from "node:assert/strict";
import { test } from "node:test";
import { CALENDAR, CLIP, CLOCK, MOVIES, ON_DECK, PINNED, SERIES, calendarForClock, calendarMonthsForClock, uid } from "./catalogue.mjs";

test("catalogue is deterministic and sized for every screen", () => {
  assert.equal(MOVIES.length, 30);
  assert.equal(SERIES.length, 20);
  assert.equal(CLOCK, "2026-10-07T12:00:00Z");
  assert.equal(uid("x"), uid("x"));
  const ids = [...MOVIES.map((m) => m.workId), ...SERIES.map((s) => s.workId), ...MOVIES.map((m) => m.fileId)];
  assert.equal(new Set(ids).size, ids.length);
  const added = [...MOVIES, ...SERIES].map((t) => t.addedAt);
  assert.equal(new Set(added).size, added.length, "every added date is distinct, so Recently Added order is fixed");
  assert.equal(ON_DECK.length, 1, "the canonical deck item only");
});

test("suite.json pinned ids exist in the catalogue", () => {
  assert.equal(MOVIES[0].workId, PINNED["movie:0"].work);
  assert.equal(SERIES[0].workId, PINNED["series:0"].work);
  assert.equal(MOVIES[1].fileId, PINNED["movie:1"].file);
  const ep = SERIES[1].seasons[1].episodes[2];
  assert.equal(ep.fileId, PINNED["series:1"].episodeFile.id);
  assert.ok(CALENDAR.every((e) => e.date.startsWith("2026-")));
});

test("the seeded clip is mp4, which Apple clients direct-play", () => {
  assert.equal(CLIP.container, "mp4");
  assert.ok(CLIP.file.endsWith(".mp4"));
});

test("calendarForClock and calendarMonthsForClock anchor relative entries to any clock", () => {
  assert.deepEqual(calendarMonthsForClock(CLOCK), ["2026-07", "2026-08", "2026-09", "2026-10", "2026-11", "2026-12"]);
  const entries = calendarForClock("2027-02-15T12:00:00Z");
  assert.equal(entries.length, CALENDAR.length);
  assert.ok(entries.some((e) => e.date === "2027-02-15"));
  assert.deepEqual(calendarMonthsForClock("2027-02-15T12:00:00Z"), ["2026-11", "2026-12", "2027-01", "2027-02", "2027-03", "2027-04"]);
});
