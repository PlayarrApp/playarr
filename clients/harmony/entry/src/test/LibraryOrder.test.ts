// entry/src/test/LibraryOrder.test.ts: core/LibraryOrder.ts against web pages/Library.tsx `orderWorks`.
import { test } from "node:test";
import { strict as assert } from "node:assert";

import { compareTitles, orderWorks } from "../main/ets/core/LibraryOrder";
import type { Work } from "../main/ets/core/Types/Work";

function work(id: string, title: string, sortTitle = "", addedAt = "2026-01-01T00:00:00Z"): Work {
  return { id, title, sort_title: sortTitle, added_at: addedAt } as unknown as Work;
}

test("numbers sort by value, as the live web movies grid", () => {
  const titles = ["12 Bridges", "10 Meadow Lane", "2 Cold 2 Stormy", "9 Arrows", "6 Underpass", "5th Tide"];
  assert.deepEqual(titles.slice().sort(compareTitles), [
    "2 Cold 2 Stormy", "5th Tide", "6 Underpass", "9 Arrows", "10 Meadow Lane", "12 Bridges",
  ]);
});

test("case and accents do not matter", () => {
  assert.equal(compareTitles("café", "Cafe"), 0);
  assert.ok(compareTitles("sample day", "SBD") < 0);
});

test("a prefix sorts first", () => {
  assert.ok(compareTitles("Harbour", "Harbours") < 0);
});

test("orders by sort title, then falls back to title", () => {
  const items = [work("a", "The 5th Tide", "5th Tide"), work("b", "2040"), work("c", "6 Underpass")];
  assert.deepEqual(orderWorks(items, "title", "asc").map((w) => w.id), ["a", "c", "b"]);
  assert.deepEqual(orderWorks(items, "title", "desc").map((w) => w.id), ["b", "c", "a"]);
});

test("date added sorts by time; other sorts keep server order", () => {
  const items = [work("a", "A", "", "2026-03-01T00:00:00Z"), work("b", "B", "", "2026-01-01T00:00:00Z")];
  assert.deepEqual(orderWorks(items, "date_added", "asc").map((w) => w.id), ["b", "a"]);
  assert.deepEqual(orderWorks(items, "recent", "asc").map((w) => w.id), ["a", "b"]);
});
