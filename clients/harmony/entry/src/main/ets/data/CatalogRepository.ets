/**
 * The only place any `pages/` code calls for catalogue data: browsing,
 * search, work detail, similar-titles, saved views and the Home screen's
 * continue-watching rail (brief section 4.8, "Catalog"). Every function
 * here wraps the single `PlayarrClient` instance from `AppContainer.ets`
 * (`getPlayarrClient`) -- this file never constructs its own
 * `PlayarrClient`, never imports `net/HttpTransport.ets` directly, and
 * never touches `@kit.NetworkKit`.
 *
 * Every function resolves to an `ApiResult<T>` (`net/ApiResult.ets`) and
 * never throws: `PlayarrClient` already guarantees that end to end, so
 * this file only ever re-shapes an already-decoded body (e.g. `CatalogPage`'s
 * `available_on` object into a real `Map`), it never re-implements retry or
 * error handling of its own.
 *
 * Be additive-tolerant, matching brief 4.8: every decode below is a plain
 * `JSON.parse(...) as T` (done once, inside `PlayarrClient`), so a field
 * this file does not know about yet is simply never read -- it can never
 * turn an otherwise-successful response into a failure.
 *
 * Endpoints covered, each backed by its own `core/Endpoints.ts` path
 * function so this file never hand-writes an `"/api/..."` literal:
 * - `GET /api/v1/catalog` -- `getCatalog(...)`. ALWAYS sends
 *   `available_only=true` regardless of what a caller's `BrowseQuery` asks
 *   for -- brief 4.8 is explicit this is required (the server default is
 *   `false`).
 * - `GET /api/v1/catalog/kinds` -- `getCatalogKinds()`. Nav destinations
 *   must be driven from this response, never from a hard-coded kind list.
 * - `GET /api/v1/catalog/search` -- `searchCatalog(...)`. Returns a
 *   `SearchResult`, deliberately NOT a `CatalogPage` (no `total`, no
 *   `available_on`).
 * - `GET /api/v1/catalog/{id}` -- `getWorkDetail(...)`.
 * - `GET /api/v1/catalog/{id}/similar` -- `getSimilarWorks(...)`. A 404 is
 *   the NORMAL case (no cached embedding), not an error: falls back to up
 *   to 3 genre queries against `getCatalog(...)`, merged and ranked by
 *   `core/SimilarScore.ts`.
 * - `GET /api/v1/views` / `GET /api/v1/views/{id}/resolve` --
 *   `getViews()` / `resolveView(...)`.
 * - `GET /api/v1/playback/progress` -- `getContinueWatching()`. Hydrates up
 *   to 10 `part_watched` works via `getWorkDetail(...)` each, ranked by
 *   `core/WatchProgressSort.ts`. An empty result is a legitimate outcome
 *   (restricted libraries silently drop rows server-side), never a bug.
 */

import { getPlayarrClient } from '../AppContainer';
import { ApiOk, ApiResult } from '../net/ApiResult';

import {
  catalogUrl,
  catalogKindsUrl,
  homeRailsUrl,
  railPreferencesUrl,
  catalogSearchUrl,
  catalogDetailUrl,
  catalogCreditsUrl,
  catalogResumePlanUrl,
  catalogResumeChoiceUrl,
  catalogResumeChoicesUrl,
  clearAllResumeChoicesUrl,
  catalogSimilarUrl,
  viewsUrl,
  viewResolveUrl,
  playbackProgressListUrl,
  playbackResumePlansUrl,
} from '../core/Endpoints.ts';
import { catalogPageSize, searchLimit, similarLimit } from '../core/AppConfig.ts';
import { isStackedPlan } from '../core/ResumePlan.ts';
import { rankSimilarCandidates } from '../core/SimilarScore.ts';
import { selectContinueWatching } from '../core/WatchProgressSort.ts';

import {
  AvailabilityBadge,
  RemoteOnlyWork,
  Work,
} from '../core/Types/Work.ts';
import { WorkDetail, WorkCredits } from '../core/Types/WorkDetail.ts';
import { ResumeChoiceRequest, ResumeOption, ResumePlan } from '../core/Types/ResumePlan.ts';
import {
  BrowseQuery,
  LanguageFacets,
  CatalogPage,
  HomeRailsResponse,
  RailPreferencesRequest,
  RailPreferencesResponse,
  SearchResult,
  ViewSummary,
  WorkKind,
} from '../core/Types/Catalog.ts';
import { WatchProgress } from '../core/Types/Playback.ts';

/**
 * Up to this many `genre` queries are issued when `getSimilarWorks` falls
 * back off a 404 (brief 4.8: "up to 3 genre queries").
 */
const MAX_SIMILAR_FALLBACK_GENRE_QUERIES: number = 3;

/** Candidates fetched per genre query by the similar-titles fallback (web: 100). */
const SIMILAR_FALLBACK_PAGE_LIMIT: number = 100;

/**
 * Up to this many `part_watched` rows are hydrated for the Home screen's
 * continue-watching rail (brief 4.8: "hydrating up to 10 part_watched
 * works").
 */
const MAX_CONTINUE_WATCHING_ENTRIES: number = 10;

/**
 * The wire shape of `GET /api/v1/catalog` / `GET /api/v1/views/{id}/resolve`
 * exactly as `JSON.parse` produces it: `available_on` arrives as a plain
 * `{[work_id]: AvailabilityBadge[]}` object, never a real `Map` (JSON has no
 * Map literal). Kept private to this file -- `decodeCatalogPage` below is
 * the only place that ever sees this shape; every other caller only ever
 * sees the real `CatalogPage` (`available_on: Map<...>`).
 */
interface CatalogPageWire {
  items: Work[];
  total: number | null;
  available_on: Object;
  remote_only: RemoteOnlyWork[];
}

/**
 * A continue-watching row: one `WatchProgress` record plus the `Work` it
 * refers to, hydrated via `getWorkDetail`. `work` carries the display data
 * (title, genres, kind, availability) the raw `WatchProgress` row does not
 * -- artwork itself is resolved separately, by `data/ArtworkRepository.ets`,
 * keyed off `progress.work_id`.
 */
export interface ContinueWatchingEntry {
  progress: WatchProgress;
  work: Work;
  stackCount?: number;
}

/**
 * Converts the raw `{[work_id]: AvailabilityBadge[]}` JSON object into a
 * real `Map`, via `Object.keys(...)` plus `Reflect.get(...)` -- never a
 * `for...in` loop and never `obj[key]` bracket-literal access, both banned
 * ArkTS constructs. `Reflect.get` accepts a dynamic (non-literal) key, so it
 * is not the banned "bracket property access" shape either.
 */
function decodeAvailableOn(raw: Object): Map<string, AvailabilityBadge[]> {
  const result = new Map<string, AvailabilityBadge[]>();
  const keys = Object.keys(raw);
  for (const key of keys) {
    const value = Reflect.get(raw, key) as AvailabilityBadge[];
    result.set(key, value);
  }
  return result;
}

function decodeCatalogPage(wire: CatalogPageWire): CatalogPage {
  const page: CatalogPage = {
    items: wire.items,
    total: wire.total,
    available_on: decodeAvailableOn(wire.available_on),
    remote_only: wire.remote_only,
  };
  return page;
}

/**
 * Re-shapes an `ApiResult<CatalogPageWire>` into an `ApiResult<CatalogPage>`
 * -- a failure passes through completely unchanged (there is nothing to
 * decode), only the success case's `available_on` is ever touched.
 */
function mapCatalogPageResult(result: ApiResult<CatalogPageWire>): ApiResult<CatalogPage> {
  if (result.kind === 'ok') {
    const ok: ApiOk<CatalogPage> = { kind: 'ok', status: result.status, value: decodeCatalogPage(result.value) };
    return ok;
  }
  return result;
}

function appendQueryPart(parts: string[], key: string, value: string): void {
  parts.push(key + '=' + encodeURIComponent(value));
}

function queryStringFromParts(parts: string[]): string {
  if (parts.length === 0) {
    return '';
  }
  return '?' + parts.join('&');
}

/**
 * Builds the `GET /api/v1/catalog` query string. `available_only=true` is
 * ALWAYS appended, regardless of `query.available_only` -- brief 4.8:
 * "Playarr must send `available_only=true`", the server default is `false`,
 * and this is the one place that guarantee is enforced for every caller.
 * `limit` defaults to `catalogPageSize` (50), `offset` to 0, matching the
 * server's own documented defaults.
 */
function buildBrowseQueryString(query: BrowseQuery): string {
  const parts: string[] = [];
  if (query.kind !== undefined) {
    appendQueryPart(parts, 'kind', query.kind);
  }
  appendQueryPart(parts, 'available_only', 'true');
  if (query.source_instance_id !== undefined) {
    appendQueryPart(parts, 'source_instance_id', query.source_instance_id);
  }
  if (query.genre !== undefined) {
    appendQueryPart(parts, 'genre', query.genre);
  }
  if (query.tag !== undefined) {
    appendQueryPart(parts, 'tag', query.tag);
  }
  if (query.audio_lang !== undefined && query.audio_lang.length > 0) {
    appendQueryPart(parts, 'audio_lang', query.audio_lang);
  }
  if (query.subtitle_lang !== undefined && query.subtitle_lang.length > 0) {
    appendQueryPart(parts, 'subtitle_lang', query.subtitle_lang);
  }
  if (query.sort !== undefined) {
    appendQueryPart(parts, 'sort', query.sort);
  }
  if (query.order !== undefined) {
    appendQueryPart(parts, 'order', query.order);
  }
  const limit = query.limit !== undefined ? query.limit : catalogPageSize;
  appendQueryPart(parts, 'limit', String(limit));
  const offset = query.offset !== undefined ? query.offset : 0;
  appendQueryPart(parts, 'offset', String(offset));
  return queryStringFromParts(parts);
}

/**
 * `GET /api/v1/catalog` (brief 4.8). `query.available_only` is ignored --
 * see `buildBrowseQueryString`'s doc comment -- `true` is always sent.
 */
export async function getCatalog(query: BrowseQuery): Promise<ApiResult<CatalogPage>> {
  const path = catalogUrl() + buildBrowseQueryString(query);
  const result = await getPlayarrClient().getJson<CatalogPageWire>(path);
  return mapCatalogPageResult(result);
}

/** `GET /api/v1/catalog/languages`: the audio and subtitle languages of a kind's titles with their counts (web Library Filters). */
export function getLanguageFacets(kind: WorkKind | undefined, audioLang: string, subtitleLang: string): Promise<ApiResult<LanguageFacets>> {
  const parts: string[] = [];
  if (kind !== undefined) {
    appendQueryPart(parts, 'kind', kind);
  }
  appendQueryPart(parts, 'available_only', 'true');
  if (audioLang.length > 0) {
    appendQueryPart(parts, 'audio_lang', audioLang);
  }
  if (subtitleLang.length > 0) {
    appendQueryPart(parts, 'subtitle_lang', subtitleLang);
  }
  return getPlayarrClient().getJson<LanguageFacets>(catalogUrl() + '/languages' + queryStringFromParts(parts));
}

/**
 * `GET /api/v1/catalog/kinds` (brief 4.8): only the kinds actually backed by
 * a configured, allowed source instance. Nav destinations must be driven
 * from this response -- never a hard-coded `WorkKind[]` list.
 */
export function getCatalogKinds(): Promise<ApiResult<WorkKind[]>> {
  return getPlayarrClient().getJson<WorkKind[]>(catalogKindsUrl());
}

/** `GET /api/v1/home/rails`: the server-curated Home rails (web TV Home renders these). */
export function getHomeRails(lang?: string): Promise<ApiResult<HomeRailsResponse>> {
  const parts: string[] = [];
  if (lang !== undefined && lang.length > 0) {
    appendQueryPart(parts, 'lang', lang);
  }
  return getPlayarrClient().getJson<HomeRailsResponse>(homeRailsUrl() + queryStringFromParts(parts));
}

/**
 * `GET /api/v1/catalog/search?q=&limit=` (brief 4.8). `limit` defaults to
 * `searchLimit` (25). Resolves to a `SearchResult` -- deliberately NOT a
 * `CatalogPage`, so there is no `total`/`available_on` to decode here.
 */
export function searchCatalog(query: string, limit?: number): Promise<ApiResult<SearchResult>> {
  const effectiveLimit = limit !== undefined ? limit : searchLimit;
  const parts: string[] = [];
  appendQueryPart(parts, 'q', query);
  appendQueryPart(parts, 'limit', String(effectiveLimit));
  const path = catalogSearchUrl() + queryStringFromParts(parts);
  return getPlayarrClient().getJson<SearchResult>(path);
}

/** `GET /api/v1/catalog/{id}` (brief 4.8). */
export function getWorkDetail(id: string): Promise<ApiResult<WorkDetail>> {
  return getPlayarrClient().getJson<WorkDetail>(catalogDetailUrl(id));
}

/** `GET /api/v1/catalog/{id}/resume-plan` for a series. */
export function getResumePlan(seriesId: string): Promise<ApiResult<ResumePlan>> {
  return getPlayarrClient().getJson<ResumePlan>(catalogResumePlanUrl(seriesId));
}

/** `POST /api/v1/catalog/{id}/resume-plan/choice`: record the option the viewer picked. */
export function recordResumeChoice(seriesId: string, option: ResumeOption): Promise<ApiResult<ResumePlan>> {
  const body: ResumeChoiceRequest = {
    kind: option.kind,
    episode_id: option.episode_id,
  };
  return getPlayarrClient().postJson<ResumeChoiceRequest, ResumePlan>(catalogResumeChoiceUrl(seriesId), body);
}

/** `DELETE /api/v1/catalog/{id}/resume-plan/choices`: forget the remembered resume choices (web's Ask again). */
export function clearResumeChoices(seriesId: string): Promise<ApiResult<Object>> {
  return getPlayarrClient().deleteJson<Object>(catalogResumeChoicesUrl(seriesId));
}

/** `DELETE /api/v1/playback/resume-plans/choices`: forget every remembered resume choice across all series. */
export function clearAllResumeChoices(): Promise<ApiResult<Object>> {
  return getPlayarrClient().deleteJson<Object>(clearAllResumeChoicesUrl());
}

/** `GET /api/v1/catalog/{id}/credits`: the work's cast and crew. */
export function getWorkCredits(id: string): Promise<ApiResult<WorkCredits>> {
  return getPlayarrClient().getJson<WorkCredits>(catalogCreditsUrl(id));
}

/**
 * `GET /api/v1/views` (brief 4.8).
 */
export function getViews(): Promise<ApiResult<ViewSummary[]>> {
  return getPlayarrClient().getJson<ViewSummary[]>(viewsUrl());
}

/**
 * `GET /api/v1/views/{id}/resolve?limit=&offset=` (brief 4.8). Resolves to
 * a real `CatalogPage`, unlike `searchCatalog`.
 */
export async function resolveView(id: string, limit?: number, offset?: number): Promise<ApiResult<CatalogPage>> {
  const parts: string[] = [];
  if (limit !== undefined) {
    appendQueryPart(parts, 'limit', String(limit));
  }
  if (offset !== undefined) {
    appendQueryPart(parts, 'offset', String(offset));
  }
  const path = viewResolveUrl(id) + queryStringFromParts(parts);
  const result = await getPlayarrClient().getJson<CatalogPageWire>(path);
  return mapCatalogPageResult(result);
}

/**
 * Merges every genre query's `items` into one de-duplicated (by `Work.id`)
 * list, excluding `target` itself. A `Map<string, Work>` is used purely as
 * an insertion-order-preserving de-dupe set keyed by id -- iteration order
 * does not matter here, `rankSimilarCandidates` re-sorts the result anyway.
 */
function mergeGenreCandidates(target: Work, pages: CatalogPage[]): Work[] {
  const merged = new Map<string, Work>();
  for (const page of pages) {
    for (const candidate of page.items) {
      if (candidate.id === target.id) {
        continue;
      }
      merged.set(candidate.id, candidate);
    }
  }
  const mergedList: Work[] = [];
  merged.forEach((work: Work): void => {
    mergedList.push(work);
  });
  return mergedList;
}

/**
 * The brief-4.8 similar-titles fallback: up to `MAX_SIMILAR_FALLBACK_GENRE_QUERIES`
 * of `target`'s own genres, each queried separately against `getCatalog`
 * (which -- via `buildBrowseQueryString` -- still always sends
 * `available_only=true`), merged, ranked by `core/SimilarScore.ts` and
 * capped at `limit`. A single genre query that itself fails is skipped
 * rather than sinking the whole fallback -- this path only runs because the
 * primary `similar` endpoint already 404'd, so a partial result here is
 * still strictly better than none. `target.genres` being empty (so no
 * queries are ever issued) legitimately resolves to an empty list, exactly
 * like brief 4.8's other "empty is not a bug" cases.
 */
async function getSimilarByGenreFallback(target: Work, limit: number): Promise<ApiResult<Work[]>> {
  const genresToQuery = target.genres.slice(0, MAX_SIMILAR_FALLBACK_GENRE_QUERIES);
  const pages: CatalogPage[] = [];

  for (const genre of genresToQuery) {
    const query: BrowseQuery = { genre: genre, limit: SIMILAR_FALLBACK_PAGE_LIMIT };  // web asks for 100 per genre, then ranks and cuts to `limit`
    const pageResult = await getCatalog(query);
    if (pageResult.kind === 'ok') {
      pages.push(pageResult.value);
    }
  }

  const merged = mergeGenreCandidates(target, pages);
  const ranked = rankSimilarCandidates(target, merged);
  const sliced = ranked.slice(0, limit);
  const ok: ApiOk<Work[]> = { kind: 'ok', status: 200, value: sliced };
  return ok;
}

/**
 * `GET /api/v1/catalog/{id}/similar?limit=` (brief 4.8). `limit` defaults to
 * `similarLimit` (20). A 404 is the NORMAL case -- no cached embedding for
 * this work -- and is never surfaced as a failure to the caller: it instead
 * triggers `getSimilarByGenreFallback`. Any other failure (network failure,
 * a non-404 HTTP failure) passes straight through unchanged.
 *
 * `target` is the `Work` being viewed (typically `WorkDetail.work` from an
 * already-fetched `getWorkDetail` call) -- this function never re-fetches
 * it, since the fallback path needs its `genres`/`kind`/`sort_title` fields
 * for scoring and the caller already has them in hand.
 */
export async function getSimilarWorks(target: Work, limit?: number): Promise<ApiResult<Work[]>> {
  const effectiveLimit = limit !== undefined ? limit : similarLimit;
  const parts: string[] = [];
  appendQueryPart(parts, 'limit', String(effectiveLimit));
  const path = catalogSimilarUrl(target.id) + queryStringFromParts(parts);

  const result = await getPlayarrClient().getJson<Work[]>(path);
  if (result.kind === 'ok' && result.value.length > 0) {
    return result;
  }
  // web: an empty list (no embeddings, as on the static parity server) fills from the library by genre, like a 404
  if (result.kind === 'ok' || (result.kind === 'http_failure' && result.status === 404)) {
    return getSimilarByGenreFallback(target, effectiveLimit);
  }
  return result;
}

/** `GET /api/v1/playback/progress`: every watch-progress row, for the cards' watch marks (web `listWatchProgress`). */
export function listWatchProgress(): Promise<ApiResult<WatchProgress[]>> {
  return getPlayarrClient().getJson<WatchProgress[]>(playbackProgressListUrl());
}

/** `GET /api/v1/playback/resume-plans`: series that currently need a resume choice. */
export function listResumePlans(): Promise<ApiResult<ResumePlan[]>> {
  return getPlayarrClient().getJson<ResumePlan[]>(playbackResumePlansUrl());
}

/**
 * The Home screen's continue-watching rail (brief 4.8 / 4.12): lists
 * `GET /api/v1/playback/progress` and `GET /api/v1/playback/resume-plans`,
 * selects/dedupes/caps it via `core/WatchProgressSort.ts#selectContinueWatching`,
 * then hydrates each surviving row's `Work` via `getWorkDetail`. A row whose work
 * has since become inaccessible (a restricted library silently dropping it, a
 * deleted title, ...) is quietly skipped rather than failing the whole rail --
 * an empty (or shorter) result is a legitimate policy outcome here, never a bug.
 */
export async function getContinueWatching(): Promise<ApiResult<ContinueWatchingEntry[]>> {
  const results = await Promise.all([
    getPlayarrClient().getJson<WatchProgress[]>(playbackProgressListUrl()),
    listResumePlans(),
  ]);
  const progressResult = results[0];
  const plansResult = results[1];
  if (progressResult.kind !== 'ok') {
    return progressResult;
  }

  const stackedBySeries = new Map<string, ResumePlan>();
  if (plansResult.kind === 'ok') {
    for (const plan of plansResult.value) {
      if (isStackedPlan(plan)) {
        stackedBySeries.set(plan.series_work_id, plan);
      }
    }
  }

  const selected = selectContinueWatching(progressResult.value, MAX_CONTINUE_WATCHING_ENTRIES);
  const entries: ContinueWatchingEntry[] = [];
  const seenWorkIds = new Set<string>();

  for (const progress of selected) {
    const detailResult = await getWorkDetail(progress.work_id);
    if (detailResult.kind === 'ok') {
      seenWorkIds.add(progress.work_id);
      const stackedPlan = stackedBySeries.get(progress.work_id);
      const entry: ContinueWatchingEntry = {
        progress: progress,
        work: detailResult.value.work,
        stackCount: stackedPlan !== undefined ? stackedPlan.options.length : 0,
      };
      entries.push(entry);
    }
  }

  const stackedEntries: ResumePlan[] = [];
  stackedBySeries.forEach((plan: ResumePlan, seriesId: string): void => {
    if (!seenWorkIds.has(seriesId)) {
      stackedEntries.push(plan);
    }
  });
  for (const plan of stackedEntries) {
    if (entries.length >= MAX_CONTINUE_WATCHING_ENTRIES) {
      break;
    }
    const detailResult = await getWorkDetail(plan.series_work_id);
    if (detailResult.kind === 'ok') {
      const target = plan.target;
      const syntheticProgress: WatchProgress = {
        work_id: plan.series_work_id,
        media_file_id: target !== undefined && target !== null ? target.media_file_id : '',
        position_ms: target !== undefined && target !== null ? target.position_ms : 0,
        duration_ms: target !== undefined && target !== null ? target.duration_ms : 0,
        state: 'part_watched',
        updated_at: '',
      };
      const entry: ContinueWatchingEntry = {
        progress: syntheticProgress,
        work: detailResult.value.work,
        stackCount: plan.options.length,
      };
      entries.push(entry);
    }
  }

  const ok: ApiOk<ContinueWatchingEntry[]> = { kind: 'ok', status: progressResult.status, value: entries };
  return ok;
}

/** `GET /api/v1/home/rails/preferences`: every enabled rail with this user's order and hidden flags. */
export function getRailPreferences(): Promise<ApiResult<RailPreferencesResponse>> {
  return getPlayarrClient().getJson<RailPreferencesResponse>(railPreferencesUrl());
}

/** `PUT /api/v1/home/rails/preferences`: saves the order and the hidden set. */
export function saveRailPreferences(request: RailPreferencesRequest): Promise<ApiResult<RailPreferencesResponse>> {
  return getPlayarrClient().putJson<RailPreferencesRequest, RailPreferencesResponse>(railPreferencesUrl(), request);
}

/** `DELETE /api/v1/home/rails/preferences`: back to the default order with nothing hidden. */
export function resetRailPreferences(): Promise<ApiResult<Object>> {
  return getPlayarrClient().deleteJson<Object>(railPreferencesUrl());
}
