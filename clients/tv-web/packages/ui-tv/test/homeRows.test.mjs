import assert from "node:assert/strict";
import test from "node:test";
import { buildBrowseRows } from "../dist/lib/homeRows.js";

const movieA = { id: "m-1", kind: "movie", title: "Test Movie A" };
const movieB = { id: "m-2", kind: "movie", title: "Test Movie B" };
const seriesA = { id: "s-1", kind: "series", title: "Sample Series 1" };
const artistA = { id: "a-1", kind: "artist", title: "Sample Artist 1" };

test("prefers non-empty server home rails in order", () => {
  const rows = buildBrowseRows(
    [
      { id: "r-1", title: "Recently Added in Movies", items: [movieA] },
      { id: "r-empty", title: "Empty Rail", items: [] },
      { id: "r-2", title: "Top Unwatched Series", items: [seriesA] },
    ],
    [movieB]
  );

  assert.deepEqual(
    rows.map((r) => ({ id: r.id, title: r.title, ids: r.works.map((w) => w.id) })),
    [
      { id: "r-1", title: "Recently Added in Movies", ids: ["m-1"] },
      { id: "r-2", title: "Top Unwatched Series", ids: ["s-1"] },
    ]
  );
});

test("falls back to kind-grouped catalog rows when server rails are missing or empty", () => {
  for (const serverRails of [null, [], [{ id: "empty", title: "Empty", items: [] }]]) {
    const rows = buildBrowseRows(serverRails, [artistA, seriesA, movieA, movieB]);
    assert.deepEqual(
      rows.map((r) => ({ id: r.id, title: r.title, ids: r.works.map((w) => w.id) })),
      [
        { id: "movie", title: "Movies", ids: ["m-1", "m-2"] },
        { id: "series", title: "Series", ids: ["s-1"] },
        { id: "artist", title: "Music", ids: ["a-1"] },
      ]
    );
  }
});

test("returns empty array when both server rails and fallback items are empty", () => {
  assert.deepEqual(buildBrowseRows(null, null), []);
  assert.deepEqual(buildBrowseRows([], []), []);
});
