import { useMemo } from "react";
import type { ApiClient, Work } from "@playarr-tv/api-client";
import { useCatalogBrowse, useHomeRails } from "@playarr-tv/api-client/react";
import { AsyncStateMessage } from "../lib/AsyncStateMessage";
import { buildBrowseRows } from "../lib/homeRows";
import { BrowseScreen, type BrowseRow } from "./BrowseScreen";

export { buildBrowseRows };

export interface BrowseScreenContainerProps {
  client: ApiClient;
  onSelectWork: (work: Work) => void;
  /** Optional language tag (`en` | `th` | `ja`) forwarded to `/api/v1/home/rails`. */
  lang?: string;
}

/**
 * Fetches the caller's ordered, localised shelves from `GET /api/v1/home/rails`
 * (the same endpoint web TV Home renders). Falls back to `GET /api/v1/catalog`
 * grouped by `Work.kind` when the server returns 404/empty or errors so older
 * servers still render a usable Home screen.
 */
export function BrowseScreenContainer({ client, onSelectWork, lang }: BrowseScreenContainerProps) {
  const railsState = useHomeRails(client, lang ? { lang } : {});
  const needsFallback = railsState.status === "empty" || railsState.status === "error";
  const catalogState = useCatalogBrowse(client, { sort: "title" }, { enabled: needsFallback });

  const rows = useMemo<BrowseRow[]>(() => {
    const serverRails = railsState.status === "ready" ? railsState.data.rails : null;
    const fallbackItems = catalogState.status === "ready" ? catalogState.data.items : null;
    return buildBrowseRows(serverRails, fallbackItems);
  }, [railsState, catalogState]);

  if (railsState.status === "loading" || railsState.status === "idle") {
    return <AsyncStateMessage kind="loading" message="Loading your library..." />;
  }
  if (needsFallback && (catalogState.status === "loading" || catalogState.status === "idle")) {
    return <AsyncStateMessage kind="loading" message="Loading your library..." />;
  }
  if (needsFallback && catalogState.status === "error") {
    const message = railsState.status === "error" ? railsState.message : catalogState.message;
    return <AsyncStateMessage kind="error" message={`Could not load the library (${message}).`} />;
  }
  if (rows.length === 0) {
    return <AsyncStateMessage kind="empty" message="Your library is empty. Add some media to get started." />;
  }

  return <BrowseScreen rows={rows} onSelectWork={onSelectWork} />;
}
