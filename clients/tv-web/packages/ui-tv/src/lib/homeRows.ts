import type { Work } from "@playarr-tv/api-client";
import type { BrowseRow } from "../screens/BrowseScreen";

const ROW_ORDER: Array<{ kind: Work["kind"]; title: string }> = [
  { kind: "movie", title: "Movies" },
  { kind: "series", title: "Series" },
  { kind: "artist", title: "Music" },
  { kind: "author", title: "Books" },
];

/**
 * Pure mapper from `/api/v1/home/rails` or a catalog page fallback into the
 * shelves rendered by `BrowseScreen`. Kept free of runtime imports so it can
 * be unit-tested directly under Node.
 */
export function buildBrowseRows(
  serverRails: ReadonlyArray<{ id: string; title: string; items: Work[] }> | null,
  fallbackItems: ReadonlyArray<Work> | null
): BrowseRow[] {
  if (serverRails && serverRails.length > 0) {
    const mapped = serverRails
      .filter((rail) => rail.items.length > 0)
      .map((rail) => ({
        id: rail.id,
        title: rail.title,
        works: rail.items,
      }));
    if (mapped.length > 0) return mapped;
  }
  if (!fallbackItems || fallbackItems.length === 0) return [];
  return ROW_ORDER.map(({ kind, title }) => ({
    id: kind,
    title,
    works: fallbackItems.filter((work) => work.kind === kind),
  })).filter((row) => row.works.length > 0);
}
