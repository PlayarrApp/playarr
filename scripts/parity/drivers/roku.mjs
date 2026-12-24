// Roku driver for the shared non-player parity suite. ECP keys drive the real device, the native PARITY console
// supplies screen/focus state, and plugin_inspect supplies an authenticated screenshot. Never use this driver
// for playback or Downloads. Run under the shared Roku-input flock and pass explicit --only, --screens and
// --checks allowlists so an accidental suite default cannot enter an unsupported screen.
// Required environment: ROKU_DEV_TARGET and ROKU_DEV_PASSWORD. Passwords stay in memory and are sent to curl
// over stdin configuration, never in argv or logs. Evidence belongs under .data, never in the repository.
import { spawnSync } from "node:child_process";
import net from "node:net";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { assetOpacityMap, buildLayoutDocument, httpAssetEvidence } from "../roku/layout-export.mjs";
import { artReadiness, createArtReadinessState, intersectingSlots, parseArtEvent, reduceArtEvent, resetArtReadinessState } from "../roku/art-readiness.mjs";

const SAFE_SCREENS = new Set([
  "home", "movies", "series", "music", "calendar-month", "calendar-week", "calendar-agenda",
  "search", "settings", "filters", "profiles", "actions", "film-detail", "series-detail",
]);
const SAFE_CHECKS = new Set([
  "home-right", "home-down", "home-down-right", "home-left-nav", "nav-down",
  "movies-grid-right", "movies-grid-down", "movies-grid-left-nav", "series-grid-down", "long-press-actions", "nav-right-stage", "detail-back",
]);
const KEY_NAMES = { up: "Up", down: "Down", left: "Left", right: "Right", select: "Select", back: "Back" };
const SUITE_FILE = resolve(dirname(fileURLToPath(import.meta.url)), "../suite.json");
const SUITE_SCREENS = JSON.parse(readFileSync(SUITE_FILE, "utf8")).screens;
const MAX_DEBUG_FRAME_BYTES = 16 * 1024;
const CALENDAR_ACTIONS = new Set([
  "back", "calNext", "calToday", "calPrev", "calView", "calLink", "calFilters", "cell", "entry", "calPlay", "calOpen", "calWatch",
]);
const CALENDAR_HEADER_ACTIONS = new Set(["back", "calNext", "calToday", "calPrev", "calView", "calLink", "calFilters"]);
const CALENDAR_KEYS = new Set(["up", "down", "left", "right", "select", "back"]);
const MAX_CALENDAR_TRACE = 32;
const CALENDAR_CONTENT_LEFT_EDGE = 154;
const ROUTE_TRACE_SCREENS = new Set(["home", "browse", "drawer"]);
const ROUTE_TRACE_BROWSE = new Set(["movie", "movies", "series", "artist", "music"]);
const ROUTE_TRACE_DRAWERS = new Set(["filters", "actions"]);
const ROUTE_TRACE_KEYS = new Set(["up", "down", "left", "right", "select", "back", "info"]);
const MAX_ROUTE_TRACE = 32;

/** The headers the channel sends for artwork (ClientHeaders in Config.brs): the client identity and a bearer token of the static account. */
export async function artHeaders(env = process.env, fetchImpl = fetch) {
  const headers = { Accept: "application/json", "X-Playarr-Client-Platform": "roku", "X-Playarr-Client-Version": "0.1.0" };
  const server = env.PARITY_SERVER_URL, name = env.PARITY_ACCOUNT_NAME;
  let password = env.PLAYARR_PARITY_STATIC_PASSWORD;
  if (!password) { try { password = /^PLAYARR_PARITY_STATIC_PASSWORD=["']?(.+?)["']?$/m.exec(readFileSync(`${process.env.HOME}/.secrets`, "utf8"))?.[1]; } catch {} }
  if (!server || !name || !password) return headers; // unknown stays unknown: the image checks then fail and report no opacity
  try {
    const res = await fetchImpl(`${server}/api/v1/auth/login`, {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ username: name, password, device_id: crypto.randomUUID(), device_name: "parity-roku-export", client_platform: "roku", client_version: "0.1.0" }),
    });
    const token = res.ok ? (await res.json()).access_token : null;
    if (token) headers.Authorization = `Bearer ${token}`;
  } catch {}
  return headers;
}

export function spawnSyncBinary(command, args, options = {}) {
  return spawnSync(command, args, { ...options, encoding: null });
}

export function sampleBackgroundPixel(jpeg) {
  const result = spawnSyncBinary("ffmpeg", [
    "-hide_banner", "-loglevel", "error", "-threads", "2", "-filter_threads", "2",
    "-i", "pipe:0", "-vf", "format=rgb24,crop=1:1:10:500", "-frames:v", "1",
    "-threads", "2", "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1",
  ], {
    input: jpeg,
    timeout: 12000,
    maxBuffer: 4096,
    stdio: ["pipe", "pipe", "ignore"],
  });
  if (result.error || result.status !== 0 || result.stdout?.length !== 3) throw new Error("Roku theme verification could not sample the background pixel");
  return { r: result.stdout[0], g: result.stdout[1], b: result.stdout[2] };
}

export function splitDebugFrames(buffer, chunk) {
  const frames = (buffer + chunk).split("\n");
  const remainder = frames.pop() ?? "";
  if (Buffer.byteLength(remainder, "utf8") > MAX_DEBUG_FRAME_BYTES ||
      frames.some((frame) => Buffer.byteLength(frame, "utf8") > MAX_DEBUG_FRAME_BYTES)) {
    return { frames: [], remainder: "", overflow: true };
  }
  return { frames, remainder, overflow: false };
}

export function parseParityLine(line) {
  const match = /PARITY\|([A-Za-z0-9_-]+)\|(.*)$/.exec(line.replace(/\r$/, ""));
  if (!match) return null;
  return { kind: match[1], value: match[2] };
}

export function parseCalendarFocus(value) {
  const match = /^([A-Za-z]+)\|(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?),(\d+(?:\.\d+)?),(\d+(?:\.\d+)?)$/.exec(value.trim());
  if (!match || !CALENDAR_ACTIONS.has(match[1])) return null;
  const [, action, ...rawRect] = match;
  const [x, y, w, h] = rawRect.map(Number);
  if (![x, y, w, h].every(Number.isFinite) || Math.abs(x) > 4000 || Math.abs(y) > 4000 || w <= 0 || h <= 0 || w > 4000 || h > 4000) return null;
  return { action, rect: { x, y, w, h } };
}

export function parseCalendarDialog(value) {
  if (typeof value !== "string") return null;
  const state = value.trim();
  return state === "open" || state === "closed" ? state : null;
}

export function parseCalendarContent(value) {
  if (typeof value !== "string") return null;
  const match = /^(month|week|agenda)\|(ready|empty|entries)$/.exec(value.trim());
  if (!match) return null;
  const [, view, content] = match;
  if ((view === "agenda" && content === "ready") || (view !== "agenda" && content !== "ready")) return null;
  return { view, content };
}

export function appendCalendarFocusTransition(trace, from, key, to, limit = MAX_CALENDAR_TRACE) {
  if (!Array.isArray(trace) || !CALENDAR_KEYS.has(key) || !Number.isInteger(limit) || limit < 1) return trace;
  limit = Math.min(limit, MAX_CALENDAR_TRACE);
  const safeFocus = (focus) => {
    if (!focus || !CALENDAR_ACTIONS.has(focus.action) || !focus.rect) return null;
    const { x, y, w, h } = focus.rect;
    if (![x, y, w, h].every(Number.isFinite) || Math.abs(x) > 4000 || Math.abs(y) > 4000 || w <= 0 || h <= 0 || w > 4000 || h > 4000) return null;
    return { action: focus.action, rect: { x, y, w, h } };
  };
  const safeFrom = safeFocus(from);
  const safeTo = safeFocus(to);
  if (!safeFrom || !safeTo) return trace;
  trace.push({ from: safeFrom, key, to: safeTo });
  if (trace.length > limit) trace.splice(0, trace.length - limit);
  return trace;
}

export function safeRouteSnapshot(state) {
  if (!state || !ROUTE_TRACE_SCREENS.has(state.screen)) return null;
  const snapshot = { screen: state.screen };
  if (ROUTE_TRACE_SCREENS.has(state.screen) && state.screen !== "home" && ROUTE_TRACE_BROWSE.has(state.browse)) {
    snapshot.browse = state.browse === "movies" ? "movie" : state.browse === "music" ? "artist" : state.browse;
  }
  if (state.screen === "drawer" && ROUTE_TRACE_DRAWERS.has(state.drawerSource)) snapshot.drawer = state.drawerSource;
  const position = state.focus && typeof state.focus === "object" ? state.focus.position : null;
  if (position && Number.isSafeInteger(position.rail) && Number.isSafeInteger(position.index)
      && position.rail >= 0 && position.index >= 0 && position.rail <= 100 && position.index <= 1000) {
    snapshot.position = { rail: position.rail, index: position.index };
  }
  return snapshot;
}

export function appendSafeRouteTransition(trace, from, key, to, limit = MAX_ROUTE_TRACE) {
  if (!Array.isArray(trace) || !ROUTE_TRACE_KEYS.has(key) || !Number.isInteger(limit) || limit < 1) return trace;
  limit = Math.min(limit, MAX_ROUTE_TRACE);
  const safeFrom = safeRouteSnapshot(from);
  const safeTo = safeRouteSnapshot(to);
  if (!safeFrom || !safeTo) return trace;
  trace.push({ from: safeFrom, key, to: safeTo });
  if (trace.length > limit) trace.splice(0, trace.length - limit);
  return trace;
}

export function createParityState() {
  return {
    screen: "", screenSeq: 0, page: "", browse: "", focus: null,
    focusSeq: 0, focusScreenSeq: 0, focusFloorAtScreen: 0, drawerSource: "",
    calendarView: "", calendarViewSeq: 0, calendarViewScreenSeq: 0,
    calendarFocus: "", calendarFocusRect: null, calendarFocusSeq: 0, calendarFocusScreenSeq: 0,
    calendarContent: null, calendarContentSeq: 0, calendarContentScreenSeq: 0,
    calendarDialogState: "", calendarDialogOpenSeq: 0, calendarDialogOpenScreenSeq: 0,
    calendarDialogClosedSeq: 0, calendarDialogClosedScreenSeq: 0,
    eventSeq: 0, artMarkers: { home: 0, movies: 0, series: 0, music: 0, calendar: 0 }, artState: createArtReadinessState(),
  };
}

export function applyParityLine(state, line) {
  const parsed = parseParityLine(line);
  if (!parsed) return false;
  const { kind, value } = parsed;
  state.eventSeq += 1;
  if (kind === "screen") {
    state.screen = value.trim();
    state.screenSeq += 1;
    state.focusFloorAtScreen = state.focusSeq;
    state.focus = null;
    state.calendarContent = null;
    state.calendarDialogState = "";
    if (state.screen === "home" || state.screen === "profiles") state.drawerSource = "";
    if (state.screen === "drawer" && !state.drawerSource) state.drawerSource = "actions";
    if (state.screen === "home") state.artMarkers.home = state.eventSeq;
  } else if (kind === "detail") {
    state.detailKind = value.trim();
  } else if (kind === "page") {
    state.page = value.trim();
    if (state.page !== "calendar") {
      state.calendarView = "";
      state.calendarContent = null;
      state.calendarDialogState = "";
    }
  } else if (kind === "calendarView") {
    const view = value.trim();
    if (!["month", "week", "agenda"].includes(view)) return false;
    state.calendarView = view;
    state.artMarkers.calendar = state.eventSeq;
    state.calendarViewSeq += 1;
    state.calendarViewScreenSeq = state.screenSeq;
  } else if (kind === "calendarFocus") {
    const focus = parseCalendarFocus(value);
    if (!focus) return false;
    state.calendarFocus = focus.action;
    state.calendarFocusRect = focus.rect;
    state.calendarFocusSeq += 1;
    state.calendarFocusScreenSeq = state.screenSeq;
  } else if (kind === "calendarContent") {
    const content = parseCalendarContent(value);
    if (!content) return false;
    state.calendarContent = content;
    state.calendarContentSeq = state.eventSeq;
    state.calendarContentScreenSeq = state.screenSeq;
  } else if (kind === "calendarDialog") {
    const dialog = parseCalendarDialog(value);
    if (!dialog) return false;
    state.calendarDialogState = dialog;
    if (dialog === "open") {
      state.calendarDialogOpenSeq = state.eventSeq;
      state.calendarDialogOpenScreenSeq = state.screenSeq;
    } else {
      state.calendarDialogClosedSeq = state.eventSeq;
      state.calendarDialogClosedScreenSeq = state.screenSeq;
    }
  } else if (kind === "browse") {
    state.browse = value.trim();
    if (state.browse === "movie" || state.browse === "movies") state.artMarkers.movies = state.eventSeq;
    if (state.browse === "series") state.artMarkers.series = state.eventSeq;
    if (state.browse === "artist" || state.browse === "music") state.artMarkers.music = state.eventSeq;
  } else if (kind === "art") {
    const event = parseArtEvent(value, state.eventSeq);
    if (!event || event.type !== "slot" || intersectingSlots([event]).length > 0) reduceArtEvent(state.artState, event);
  } else if (kind === "focus") {
    const positioned = /^(.*)\|@([0-9]+):([0-9]+)$/.exec(value.trim());
    state.focus = positioned
      ? { label: positioned[1], position: { rail: Number(positioned[2]), index: Number(positioned[3]) } }
      : value.trim();
    state.focusSeq += 1;
    state.focusScreenSeq = state.screenSeq;
  }
  return true;
}

export async function requestEcp(url, method = "POST", fetcher = fetch) {
  try {
    return await fetcher(url, {
      method,
      headers: { connection: "close" },
      signal: AbortSignal.timeout(8000),
    });
  } catch {
    throw new Error("Roku ECP transport failed; no automatic retry was attempted and the device outcome may be unknown");
  }
}

function option(args, name) {
  const i = args.indexOf(`--${name}`);
  return i >= 0 ? args[i + 1] ?? "" : "";
}

export function validateRunArgs(args) {
  const only = option(args, "only").split(",").filter(Boolean);
  if (!only.length || only.some((x) => !["screens", "dpad"].includes(x))) {
    throw new Error("Roku driver requires explicit --only screens,dpad (or --only screens); downloads and performance are unsupported");
  }
  if (only.includes("screens")) {
    const screens = option(args, "screens").split(",").filter(Boolean);
    if (!screens.length) throw new Error("Roku driver requires an explicit non-player --screens allowlist");
    const unsafe = screens.filter((x) => !SAFE_SCREENS.has(x) && !(x === "player-controls" && process.env.ROKU_PARITY_PLAYER_FRAME === "1"));
    if (unsafe.length) throw new Error(`Roku driver refuses unsupported screen(s): ${unsafe.join(", ")}`);
  }
  if (only.includes("dpad")) {
    const checks = option(args, "checks").split(",").filter(Boolean);
    if (!checks.length) throw new Error("Roku driver requires an explicit non-player --checks allowlist");
    const unsafe = checks.filter((x) => !SAFE_CHECKS.has(x));
    if (unsafe.length) throw new Error(`Roku driver refuses unsupported D-pad check(s): ${unsafe.join(", ")}`);
  }
  return true;
}

export function hasFreshScreenFocus(state, expectedScreen, expectedFocus, afterScreenSeq, afterFocusSeq) {
  return state.screenSeq > afterScreenSeq
    && state.screen === expectedScreen
    && state.focusSeq > afterFocusSeq
    && state.focusScreenSeq === state.screenSeq
    && state.focus === expectedFocus;
}

export function hasFreshProfilesScreen(state, afterScreenSeq) {
  return state.screenSeq > afterScreenSeq && state.screen === "profiles";
}

export function hasFreshHomeContentFocus(state, afterScreenSeq, afterFocusSeq) {
  const position = state.focus?.position;
  return state.screen === "home"
    && state.screenSeq > afterScreenSeq
    && state.focusSeq > afterFocusSeq
    && state.focusScreenSeq === state.screenSeq
    && Number.isInteger(position?.rail) && position.rail >= 0
    && Number.isInteger(position?.index) && position.index >= 0;
}

export function hasFreshBrowseFocus(state, expectedBrowse, afterScreenSeq, afterFocusSeq) {
  const browseMatches = state.browse === expectedBrowse
    || (expectedBrowse === "movie" && state.browse === "movies")
    || (expectedBrowse === "movies" && state.browse === "movie");
  return state.screen === "browse"
    && state.screenSeq > afterScreenSeq
    && browseMatches
    && state.focus !== null
    && state.focusSeq > afterFocusSeq
    && state.focusScreenSeq === state.screenSeq;
}

export function hasFreshCalendarView(state, expectedView, afterViewSeq) {
  return state.screen === "page"
    && state.page === "calendar"
    && state.calendarView === expectedView
    && state.calendarViewSeq > afterViewSeq
    && state.calendarViewScreenSeq === state.screenSeq;
}

export function hasFreshCalendarFocus(state, afterScreenSeq, afterFocusSeq) {
  return state.screen === "page"
    && state.page === "calendar"
    && state.screenSeq > afterScreenSeq
    && state.calendarFocus !== ""
    && state.calendarFocusSeq > afterFocusSeq
    && state.calendarFocusScreenSeq === state.screenSeq;
}

export function hasFreshCalendarContent(state, expectedView, afterContentSeq) {
  return state.screen === "page"
    && state.page === "calendar"
    && state.calendarContent?.view === expectedView
    && state.calendarContentSeq > afterContentSeq
    && state.calendarContentScreenSeq === state.screenSeq;
}

export function hasFreshCalendarDialogClosure(state, afterEventSeq) {
  return state.screen === "page"
    && state.page === "calendar"
    && state.calendarDialogState === "closed"
    && state.calendarDialogOpenSeq > afterEventSeq
    && state.calendarDialogClosedSeq > state.calendarDialogOpenSeq
    && state.calendarDialogOpenScreenSeq === state.screenSeq
    && state.calendarDialogClosedScreenSeq === state.screenSeq;
}

export function calendarReadinessSnapshot(state, expectedView, baseline = {}) {
  const safeSequence = (value) => Number.isSafeInteger(value) && value >= 0 ? value : null;
  const safeView = (value) => ["month", "week", "agenda"].includes(value) ? value : "";
  const safeContentState = (value) => ["ready", "empty", "entries"].includes(value) ? value : "";
  const after = (sequence, baselineSequence) => sequence !== null && baselineSequence !== null && sequence > baselineSequence;
  const target = safeView(expectedView);
  const currentScreenSeq = safeSequence(state?.screenSeq);
  const isCalendarPage = state?.screen === "page" && state?.page === "calendar";
  const view = safeView(state?.calendarView);
  const viewSeq = safeSequence(state?.calendarViewSeq);
  const viewScreenSeq = safeSequence(state?.calendarViewScreenSeq);
  const viewBaselineSeq = safeSequence(baseline.viewSeq);
  const contentView = safeView(state?.calendarContent?.view);
  const contentState = safeContentState(state?.calendarContent?.content);
  const contentSeq = safeSequence(state?.calendarContentSeq);
  const contentScreenSeq = safeSequence(state?.calendarContentScreenSeq);
  const contentBaselineSeq = safeSequence(baseline.contentSeq);
  const dialogState = ["open", "closed"].includes(state?.calendarDialogState) ? state.calendarDialogState : "";
  const dialogOpenSeq = safeSequence(state?.calendarDialogOpenSeq);
  const dialogClosedSeq = safeSequence(state?.calendarDialogClosedSeq);
  const dialogOpenScreenSeq = safeSequence(state?.calendarDialogOpenScreenSeq);
  const dialogClosedScreenSeq = safeSequence(state?.calendarDialogClosedScreenSeq);
  const dialogBaselineSeq = safeSequence(baseline.dialogSeq);
  const viewAfterBaseline = after(viewSeq, viewBaselineSeq);
  const contentAfterBaseline = after(contentSeq, contentBaselineSeq);
  const dialogOpenAfterBaseline = after(dialogOpenSeq, dialogBaselineSeq);
  const dialogClosedAfterOpen = dialogOpenSeq !== null && dialogClosedSeq !== null && dialogClosedSeq > dialogOpenSeq;
  const viewScreenSeqMatches = currentScreenSeq !== null && viewScreenSeq === currentScreenSeq;
  const contentScreenSeqMatches = currentScreenSeq !== null && contentScreenSeq === currentScreenSeq;
  const dialogOpenScreenSeqMatches = currentScreenSeq !== null && dialogOpenScreenSeq === currentScreenSeq;
  const dialogClosedScreenSeqMatches = currentScreenSeq !== null && dialogClosedScreenSeq === currentScreenSeq;

  return {
    targetView: target,
    calendarPage: isCalendarPage,
    screenSeq: currentScreenSeq,
    view: {
      expected: target,
      observed: view,
      seq: viewSeq,
      baselineSeq: viewBaselineSeq,
      screenSeq: viewScreenSeq,
      afterBaseline: viewAfterBaseline,
      screenSeqMatches: viewScreenSeqMatches,
      fresh: !!target && isCalendarPage && view === target && viewAfterBaseline && viewScreenSeqMatches,
    },
    content: {
      expectedView: target,
      observedView: contentView,
      observedState: contentState,
      seq: contentSeq,
      baselineSeq: contentBaselineSeq,
      screenSeq: contentScreenSeq,
      afterBaseline: contentAfterBaseline,
      screenSeqMatches: contentScreenSeqMatches,
      fresh: !!target && isCalendarPage && contentView === target && contentAfterBaseline && contentScreenSeqMatches,
    },
    dialog: {
      state: dialogState,
      openSeq: dialogOpenSeq,
      closedSeq: dialogClosedSeq,
      baselineSeq: dialogBaselineSeq,
      openScreenSeq: dialogOpenScreenSeq,
      closedScreenSeq: dialogClosedScreenSeq,
      openAfterBaseline: dialogOpenAfterBaseline,
      closedAfterOpen: dialogClosedAfterOpen,
      openScreenSeqMatches: dialogOpenScreenSeqMatches,
      closedScreenSeqMatches: dialogClosedScreenSeqMatches,
      freshClosure: isCalendarPage && dialogState === "closed" && dialogOpenAfterBaseline
        && dialogClosedAfterOpen && dialogOpenScreenSeqMatches && dialogClosedScreenSeqMatches,
    },
  };
}

export function calendarCellLeftEdgeAction(focus) {
  if (!focus || focus.action !== "cell" || !Number.isFinite(focus.rect?.x)) return "unknown";
  if (focus.rect.x < CALENDAR_CONTENT_LEFT_EDGE) return "unknown";
  // A first-column whole-cell stop starts at the grid edge; its chip stop sits 5.8 px in.
  if (focus.rect.x <= CALENDAR_CONTENT_LEFT_EDGE + 7) return "edge";
  return "left";
}

// Same grid row: a whole-cell stop (centre 75 px down) and a chip stop (centre 22 px down) of one row are at most 53 px apart; the next row is 150 px away.
const CALENDAR_SAME_ROW_DY = 60;
export function calendarFocusTransitionError(from, key, to) {
  if (!from || !to || !CALENDAR_ACTIONS.has(from.action) || !CALENDAR_ACTIONS.has(to.action)) return null;
  const fromX = from.rect.x + from.rect.w / 2;
  const fromY = from.rect.y + from.rect.h / 2;
  const toX = to.rect.x + to.rect.w / 2;
  const toY = to.rect.y + to.rect.h / 2;
  if (from.action === "cell" && key === "right" &&
      (to.action !== "cell" || Math.abs(toY - fromY) > CALENDAR_SAME_ROW_DY || toX <= fromX + 1)) {
    return "calendar-right-did-not-move-to-a-later-cell-in-the-same-row";
  }
  if (from.action === "cell" && key === "left" &&
      (to.action !== "cell" || Math.abs(toY - fromY) > CALENDAR_SAME_ROW_DY || toX >= fromX - 1)) {
    return "calendar-left-did-not-move-to-an-earlier-cell-in-the-same-row";
  }
  if (from.action === "cell" && key === "up") {
    if (to.action === "cell" && toY >= fromY - 1) return "calendar-up-did-not-move-to-an-earlier-row";
    if (to.action !== "cell" && !CALENDAR_HEADER_ACTIONS.has(to.action)) return "cell-up-did-not-reach-calendar-header";
  }
  if (CALENDAR_HEADER_ACTIONS.has(from.action) && CALENDAR_HEADER_ACTIONS.has(to.action)) {
    if (key === "left" && toX >= fromX - 1) return "calendar-header-left-did-not-move-left";
    if (key === "right" && toX <= fromX + 1) return "calendar-header-right-did-not-move-right";
    if (key === "up" && toY >= fromY - 1) return "calendar-header-up-did-not-move-up";
    if (key === "down" && toY <= fromY + 1) return "calendar-header-down-did-not-move-down";
  }
  return null;
}

export function themePixelMatches(pixel, theme) {
  if (!pixel || ![pixel.r, pixel.g, pixel.b].every(Number.isFinite)) return false;
  if (theme === "dark") return pixel.r < 80 && pixel.g < 80 && pixel.b < 80;
  if (theme === "light") return pixel.r > 220 && pixel.g > 220 && pixel.b > 210;
  return false;
}

export function isActivePlayerResponse(xml) {
  const state = /<player\b[^>]*\bstate="([^"]+)"/i.exec(xml)?.[1]?.toLowerCase();
  return state === undefined || !["close", "closed", "stopped", "none", "idle"].includes(state);
}

export function isLaunchErrorBody(body) {
  return /<\s*(?:error|failure)\b/i.test(body)
    || /^\s*(?:error|failed|failure|unable|cannot|can't|not found)\b/i.test(body)
    || /["'](?:error|failure)["']\s*:/i.test(body);
}

function parseKeySequence(keys = []) {
  const out = [];
  for (const token of keys) {
    const match = /^(up|down|left|right|select|back)(?::long|\*([1-9][0-9]*))?$/.exec(token);
    if (!match) throw new Error(`unsupported suite key token: ${token}`);
    const [, key, count] = match;
    for (let i = 0; i < (count ? Number(count) : 1); i += 1) out.push({ key, long: token.endsWith(":long") });
  }
  return out;
}

export function routeForState(screen, page, browse, drawerSource, calendarView = "", detailKind = "") {
  if (screen === "home") return "/";
  if (screen === "profiles") return "/profiles";
  if (screen === "search") return "/search";
  if (screen === "settings") return "/settings";
  if (screen === "playback") return "/player/unsupported";
  if (screen === "detail") return detailKind === "series" ? "/series/unsupported" : "/movies/unsupported";
  if (screen === "browse") {
    const kind = browse || "";
    if (kind === "movie" || kind === "movies") return "/movies";
    if (kind === "series") return "/series";
    if (kind === "artist" || kind === "music") return "/music";
    return null;
  }
  if (screen === "page") {
    if (page === "calendar") {
      if (calendarView === "agenda") return "/calendar";
      if (calendarView === "month" || calendarView === "week") return `/calendar?view=${calendarView}`;
      return null;
    }
    if (["watchlist", "requests", "clients", "household"].includes(page)) return `/${page}`;
    if (page === "settings") return "/settings";
    return null;
  }
  if (screen === "drawer") {
    if (drawerSource === "filters") return "/movies?panel=filters";
    if (browse === "movie" || browse === "movies") return "/movies";
    if (browse === "series") return "/series";
    return null;
  }
  if (screen === "playlists") return "/playlists";
  if (screen === "pairing") return "/login/qr";
  if (screen === "status") return "/status";
  return null;
}

export function createDriver({ out, args = [] } = {}) {
  validateRunArgs(args);
  const env = process.env;
  const target = env.ROKU_DEV_TARGET;
  const password = env.ROKU_DEV_PASSWORD;
  if (!target) throw new Error("ROKU_DEV_TARGET is required");
  if (!password) throw new Error("ROKU_DEV_PASSWORD is required");

  const ecp = `http://${target}:8060`;
  const keyDelay = Math.max(300, Number(env.ROKU_PARITY_KEY_DELAY_MS ?? 850));
  const selectDelay = Math.max(1000, Number(env.ROKU_PARITY_SELECT_DELAY_MS ?? 2600));
  const artEnabled = env.ROKU_ART_READINESS !== "0";
  // The frozen suite clock (PARITY_FIXED_NOW, 2026-10-07T12:00:00Z by default) goes to the channel as a launch argument; "0" opts out.
  const pinArg = env.ROKU_PARITY_CLOCK === "0" ? "" : `&parityNow=${encodeURIComponent(env.PARITY_FIXED_NOW ?? "2026-10-07T12:00:00Z")}`;
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const parityState = createParityState();
  let socket;
  let debugBuffer = "";
  let screen = "";
  let screenSeq = 0;
  let page = "";
  let browse = "";
  let focus = null;
  let focusSeq = 0;
  let focusScreenSeq = 0;
  let focusFloorAtScreen = 0;
  let drawerSource = "";
  let lastRoute = null;
  let debugFailure = false;
  let lastScreenshotGeneration = 0;

  const resetObservedState = () => {
    debugBuffer = "";
    Object.assign(parityState, { screen: "", page: "", browse: "", focus: null, drawerSource: "", detailKind: "", calendarView: "", calendarFocus: "", calendarFocusRect: null });
    screen = "";
    page = "";
    browse = "";
    focus = null;
    drawerSource = "";
    lastRoute = null;
  };

  const assertDebug = () => {
    if (!socket || socket.destroyed || debugFailure) throw new Error("Roku debug console is unavailable; refusing to infer route or focus state");
  };

  const closeDebug = async () => {
    const previous = socket;
    socket = null;
    if (!previous || previous.closed) return;
    await new Promise((resolveClose) => {
      previous.once("close", resolveClose);
      if (!previous.destroyed) previous.destroy();
    });
  };

  const connectDebug = async () => {
    await closeDebug();
    debugBuffer = "";
    debugFailure = false;
    const connection = net.createConnection({ host: target, port: 8085 });
    socket = connection;
    connection.setEncoding("utf8");
    connection.setTimeout(150000); // longer than the 90 s artwork wait, when the app prints nothing
    connection.on("data", (chunk) => {
      if (socket !== connection) return;
      const split = splitDebugFrames(debugBuffer, chunk);
      if (split.overflow) {
        debugBuffer = "";
        debugFailure = true;
        connection.destroy();
        return;
      }
      debugBuffer = split.remainder;
      for (const line of split.frames) ingest(line);
    });
    connection.on("error", () => { if (socket === connection) debugFailure = true; });
    connection.on("timeout", () => {
      if (socket === connection) debugFailure = true;
      connection.destroy(new Error("Roku debug console timed out"));
    });
    await new Promise((resolveConnect, rejectConnect) => {
      connection.once("connect", resolveConnect);
      connection.once("error", rejectConnect);
    });
  };

  const sendEcp = async (path, method = "POST") => {
    const response = await requestEcp(`${ecp}/${path}`, method);
    if (!response.ok) throw new Error(`Roku ECP request failed (${response.status})`);
    if (path.split("?")[0] === "launch/dev") {
      let body;
      try {
        body = await response.text();
      } catch {
        throw new Error("Roku ECP launch response could not be read; device outcome may be unknown");
      }
      if (isLaunchErrorBody(body)) throw new Error("Roku ECP launch/dev returned an error response body");
    }
    return response;
  };

  // The firmware's own tree of rendered nodes (bounds, colour, text, visibility): the source of the layout document.
  const fetchAppUi = async () => (await sendEcp("query/app-ui", "GET")).text();
  let seekAt = -1;
  const ingest = (line) => {
    const at = /PARITY\|seekat\|(\d+)/.exec(line);
    if (at) seekAt = Number(at[1]); // the channel's own Video position once it holds the seek, in ms
    if (!applyParityLine(parityState, line)) return;
    screen = parityState.screen;
    screenSeq = parityState.screenSeq;
    page = parityState.page;
    browse = parityState.browse;
    focus = parityState.focus;
    focusSeq = parityState.focusSeq;
    focusScreenSeq = parityState.focusScreenSeq;
    focusFloorAtScreen = parityState.focusFloorAtScreen;
    drawerSource = parityState.drawerSource;
  };

  const press = async (key, { long = false } = {}) => {
    const ecpName = KEY_NAMES[key];
    if (!ecpName) throw new Error(`Roku key is unsupported: ${key}`);
    if (long) {
      await sendEcp(`keydown/${ecpName}`);
      await sleep(1100);
      await sendEcp(`keyup/${ecpName}`);
    } else {
      await sendEcp(`keypress/${ecpName}`);
    }
    await sleep(key === "select" || key === "back" ? selectDelay : keyDelay);
    if (long && key === "select") {
      drawerSource = "actions";
      parityState.drawerSource = drawerSource;
    }
    const actual = routeForState(screen, page, browse, drawerSource, parityState.calendarView, parityState.detailKind);
    if (actual) lastRoute = actual;
    if (screen === "playback") throw new Error("Roku parity driver stopped before capturing a player screen");
  };

  const waitFor = async (predicate, label, timeoutMs = 45000) => {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      assertDebug();
      if (predicate()) return;
      await sleep(250);
    }
    throw new Error(`Roku did not reach ${label}`);
  };

  const waitForArt = async (scope) => {
    const afterSeq = parityState.artMarkers[scope];
    const deadline = Date.now() + 90000;
    let lastReason = "no-fresh-generation";
    while (Date.now() < deadline) {
      assertDebug();
      const candidates = [...parityState.artState.generations.values()]
        .filter((generation) => generation.scope === scope && generation.began && generation.beginSeq > afterSeq)
        .sort((a, b) => b.generation - a.generation);
      if (candidates.length) {
        const result = artReadiness(candidates[0], { scope, afterSeq });
        if (result.ready) return;
        lastReason = result.reason;
        if (result.reason === "art-failed" || result.reason === "no-required-art-slots") break;
      }
      await sleep(250);
    }
    const last = [...parityState.artState.generations.values()].filter((g) => g.scope === scope).sort((a, b) => b.generation - a.generation)[0];
    const detail = last ? ` (generation ${last.generation}: ${last.slots.size} slots, ${last.expectedCount} expected)` : "";
    throw new Error(`Roku art readiness rejected ${scope} capture: ${lastReason}${detail}`);
  };

  const waitForBrowseGrid = async () => {
    const scope = ["movie", "movies"].includes(browse) ? "movies" : browse === "series" ? "series" : null;
    if (artEnabled && scope) await waitForArt(scope);
    await sleep(1500);
  };

  const launchProfiles = async () => {
    await closeDebug();
    resetObservedState();
    await sendEcp("keypress/Home").catch(() => {});
    // Match the established device cold-start: Roku needs time to background the channel
    // before `launch/dev` reliably emits a new screen event on the debug console.
    await sleep(4000);
    if (artEnabled) {
      resetArtReadinessState(parityState.artState);
      parityState.artMarkers = { home: 0, movies: 0, series: 0, music: 0, calendar: 0 };
    }
    const beforeScreenSeq = screenSeq;
    resetObservedState();
    await sendEcp(`launch/dev${artEnabled ? `?parityArtReady=1${pinArg}` : ""}`);
    await connectDebug();
    try {
      await waitFor(() => hasFreshProfilesScreen({ screen, screenSeq }, beforeScreenSeq), "fresh signed-in Profiles screen", 40000);
    } catch {
      if (screen === "pairing") throw new Error("Roku remained on the pairing screen; no fresh signed-in Profiles screen arrived");
      if (screen === "status") throw new Error("Roku remained on the status screen; no fresh signed-in Profiles screen arrived");
      throw new Error(`Roku did not reach a fresh profile picker event after cold launch (screen=${screen || "none"}, newScreenEvents=${screenSeq - beforeScreenSeq}, debugConnected=${!!socket && !socket.destroyed && !debugFailure})`);
    }
    await sleep(3000);
    // Resume can retain focus on a bottom-row action. This deterministic path restores the first profile.
    for (const key of ["down", "down", "left", "up"]) {
      await sendEcp(`keypress/${KEY_NAMES[key]}`);
      await sleep(650);
    }
    // The focused profile is read from the screen itself (the focused ProfileAvatar item and the name of its button), not from a focus
    // event: the keys above may leave focus where it already was, which sends no event.
    const wanted = process.env.ROKU_PROFILE_NAME ?? "Device Test";
    const focusedProfile = (xml) => {
      const at = xml.search(/<ProfileAvatar\b[^>]*\bfocused="true"/);
      if (at < 0) return "";
      return /name="hit\|button\|0\|([^"]*)"/.exec(xml.slice(at))?.[1] ?? "";
    };
    let seen = "none";
    const profileDeadline = Date.now() + 10000;
    for (;;) {
      seen = focusedProfile(await fetchAppUi());
      if (seen.startsWith(`${wanted},`)) break;
      if (Date.now() > profileDeadline) throw new Error(`Roku did not focus the ${wanted} profile (focused: ${seen || "none"}); refusing to select another profile`);
      await sleep(400);
    }
  };

  let playerShot = false;
  let playerBare = false; // design report: the paused frame with the controls taken down
  const toHome = async () => {
    await launchProfiles();
    const beforeHomeScreenSeq = screenSeq;
    const beforeHomeFocusSeq = focusSeq;
    await sendEcp("keypress/Select");
    try {
      await waitFor(() => hasFreshHomeContentFocus({ screen, screenSeq, focus, focusSeq, focusScreenSeq }, beforeHomeScreenSeq, beforeHomeFocusSeq), "fresh positioned Home content focus", 20000);
    } catch {
      if (screen === "pairing") throw new Error("Roku returned to pairing while opening Home");
      if (screen === "home") throw new Error("Roku Home did not report fresh positioned content focus");
      throw new Error(`Roku did not reach fresh Home content focus (screen=${screen || "none"}, newScreenEvents=${screenSeq - beforeHomeScreenSeq})`);
    }
    lastRoute = "/";
    await sleep(4000); // rails still load art for a moment; an early Down key is dropped
  };

  const setThemeFromProfiles = async (theme) => {
    await launchProfiles();
    await sendEcp("keypress/Up");
    await sleep(keyDelay);
    await sendEcp("keypress/Select");
    await sleep(700);
    const index = theme === "light" ? 1 : 2;
    // Dialog buttons are a vertical list. Drive to the last button and back to the first
    // so the target index is independent of any retained button focus from a prior dialog.
    for (let i = 0; i < 6; i += 1) {
      await sendEcp("keypress/Down");
      await sleep(250);
    }
    for (let i = 0; i < 6; i += 1) {
      await sendEcp("keypress/Up");
      await sleep(250);
    }
    for (let i = 0; i < index; i += 1) {
      await sendEcp("keypress/Down");
      await sleep(500);
    }
    await sendEcp("keypress/Select");
    await sleep(1500);
    if (screen !== "profiles") throw new Error("Theme picker left the profile screen unexpectedly");
    const { jpeg } = captureFrame();
    const pixel = sampleBackgroundPixel(jpeg);
    if (!themePixelMatches(pixel, theme)) {
      throw new Error(`Roku did not apply requested ${theme} theme (background pixel ${pixel.r},${pixel.g},${pixel.b})`);
    }
  };

  const curlConfig = (url, form = "") => {
    const quote = (value) => `"${String(value).replace(/\\/g, "\\\\").replace(/"/g, "\\\"").replace(/[\r\n]/g, "")}"`;
    return [
      `url = ${quote(url)}`,
      `user = ${quote(`rokudev:${password}`)}`,
      "digest",
      "fail",
      "silent",
      "show-error",
      "max-time = 30",
      ...(form ? [`form = ${quote(form)}`] : []),
      "",
    ].join("\n");
  };

  const curl = (config) => {
    const result = spawnSyncBinary("curl", ["--config", "-"], {
      input: config,
      timeout: 35000,
      maxBuffer: 64 << 20,
      stdio: ["pipe", "pipe", "ignore"],
    });
    if (result.error || result.status !== 0) throw new Error("Roku screenshot request failed");
    return result.stdout;
  };

  const pngFromJpeg = (jpeg) => {
    const result = spawnSyncBinary("ffmpeg", ["-hide_banner", "-loglevel", "error", "-threads", "2", "-filter_threads", "2", "-i", "pipe:0", "-threads", "2", "-f", "image2pipe", "-vcodec", "png", "pipe:1"], {
      input: jpeg,
      timeout: 20000,
      maxBuffer: 64 << 20,
      stdio: ["pipe", "pipe", "ignore"],
    });
    if (result.error || result.status !== 0 || !result.stdout?.length) throw new Error("Roku screenshot conversion failed");
    return result.stdout;
  };

  const captureFrame = () => {
    const html = curl(curlConfig(`http://${target}/plugin_inspect`, "mysubmit=Screenshot")).toString("utf8");
    const match = /pkgs\/dev\.[a-z]+\?time=(\d+)/.exec(html);
    if (!match) throw new Error("Roku dev installer did not return a screenshot path");
    const generation = Number(match[1]);
    if (!Number.isSafeInteger(generation) || generation <= lastScreenshotGeneration) {
      throw new Error("Roku screenshot generation is stale or did not advance");
    }
    const jpeg = curl(curlConfig(`http://${target}/${match[0]}`));
    if (jpeg.length < 10000 || jpeg[0] !== 0xff || jpeg[1] !== 0xd8) throw new Error("Roku screenshot was not a valid JPEG frame");
    lastScreenshotGeneration = generation;
    return { jpeg, generation };
  };

  // Several suite screens share a route (actions and movies are both /movies): the runner names the one it wants.
  let captureTarget = "";
  const exactSuiteScreen = (path) => {
    const wanted = SUITE_SCREENS.find((item) => item.id === captureTarget && (item.route === path || item.match === path));
    if (wanted) return wanted;
    return SUITE_SCREENS.find((item) => item.route === path || item.match === path);
  };

  // Title detail by its web path: the channel opens it itself (launch arg route=, honoured only with parityArtReady=1), so no key
  // walk through a library whose order can change. Never plays anything.
  const openDetailRoute = async (path) => {
    if (!artEnabled) throw new Error("Roku detail routes need ROKU_ART_READINESS=1 (the channel honours route= only in parity mode)");
    await closeDebug();
    resetObservedState();
    await sendEcp("keypress/Home").catch(() => {});
    await sleep(4000);
    resetArtReadinessState(parityState.artState);
    resetObservedState();
    await sendEcp(`launch/dev?parityArtReady=1${pinArg}&route=${encodeURIComponent(path)}`);
    await connectDebug();
    await waitFor(() => screen === "detail" && !!parityState.detailKind, `detail screen for ${path}`, 60000);
    await waitFor(() => focus !== null && focusScreenSeq === screenSeq, "detail focus", 40000);
    await sleep(20000); // hero art, chapter stills and cast photos arrive after the page reports focus
    lastRoute = routeForState(screen, page, browse, drawerSource, parityState.calendarView, parityState.detailKind);
  };

  // Design-report routes (docs: design-report/SCREENS-ALL.md): the channel opens the screen itself from the web path (launch argument route=,
  // parity mode only; MainScene.brs openDesignRoute), so no key walk depends on the fixture. Never plays or changes a preference.
  const DESIGN_SCREEN = (path) => {
    const head = path.split("?")[0].split("/")[1] ?? "";
    if (["watchlist", "requests", "calendar", "household", "clients", "settings"].includes(head)) return "page";
    if (head === "playlists") return "playlists";
    if (head === "sites") return "browse";
    if (head === "music") return "detail";
    if (head === "search") return "search";
    if (head === "login" || head === "link") return "pairing";
    return "";
  };
  let allowPairingShot = false;
  const openDesignRoute = async (path) => {
    const wanted = DESIGN_SCREEN(path);
    if (!wanted) throw new Error(`Roku has no design route for ${path}`);
    if (!artEnabled) throw new Error("Roku design routes need ROKU_ART_READINESS=1");
    await closeDebug();
    resetObservedState();
    await sendEcp("keypress/Home").catch(() => {});
    await sleep(4000);
    resetArtReadinessState(parityState.artState);
    resetObservedState();
    allowPairingShot = wanted === "pairing";
    await sendEcp(`launch/dev?parityArtReady=1${pinArg}&route=${encodeURIComponent(path)}`);
    await connectDebug();
    await waitFor(() => screen === wanted, `${wanted} screen for ${path}`, 60000);
    if (wanted === "detail") await waitFor(() => focus !== null && focusScreenSeq === screenSeq, "detail focus", 40000);
    await sleep(wanted === "detail" ? 20000 : 14000); // lists, artwork and the settings panels arrive after the screen event
    if (screen !== wanted) throw new Error(`Roku left ${wanted} for ${screen} while loading ${path}`);
    lastRoute = path;
  };

  // player-controls (opt-in, ROKU_PARITY_PLAYER_FRAME=1, parity channel only): open the pinned film by route, press Play, pause at about 2 s
  // (the web ref pauses the static clip there) and raise the controls. The channel draws the clip frame behind them in parity mode.
  const openPlayerControls = async () => {
    const film = SUITE_SCREENS.find((item) => item.id === "film-detail")?.open;
    if (!film) throw new Error("suite has no pinned film for player-controls");
    await openDetailRoute(film);
    await sendEcp("keypress/Select");
    const deadline = Date.now() + 40000;
    for (;;) {
      if (Date.now() > deadline) throw new Error("Roku player did not reach 1.9 s within 40 s");
      const xml = await (await sendEcp("query/media-player", "GET")).text();
      const ms = Number(/<position>(\d+) ms/.exec(xml)?.[1] ?? "0");
      if (/<player\b[^>]*\bstate="play"/i.test(xml) && ms >= 1900) break;
      await sleep(100);
    }
    // Exactly 2.000 s, paused: seek through the channel's parity input, then wait until the player reports 2000 ms twice in a row.
    let hits = 0;
    let lastSeen = "none";
    let sent = false;
    const seekDeadline = Date.now() + 30000;
    const seekTrail = [];
    while (hits < 2) {
      if (Date.now() > seekDeadline) throw new Error(`Roku player did not settle at 2.000 s (last ${lastSeen}; trail ${seekTrail.join(" ")})`);
      // The seek input is sent once, after the player has been playing past 1.9 s; the channel acknowledges it with seekat 2000.
      if (!sent) { seekAt = -1; await sendEcp(`input?paritySeek=2000`); sent = true; }
      await sleep(900);
      const xml = await (await sendEcp("query/media-player", "GET")).text();
      const ms = Number(/<position>(\d+) ms/.exec(xml)?.[1] ?? "0");
      const paused = /<player\b[^>]*\bstate="pause"/i.test(xml);
      lastSeen = `${paused ? "pause" : "other"} ${ms} ms`;
      seekTrail.push(`${paused ? "P" : "o"}${ms}@${seekAt}`);
      // ECP's own state and position are the pipeline's and lag behind the channel (it kept reporting the pre-seek 8.0 s in a state other than pause
      // after the channel held 2000 ms), so they are only logged. The exact position is the channel's Video node, reported once held.
      hits = seekAt === 2000 ? hits + 1 : 0;
    }
    // The controls may already be up after the seek; a key on up controls moves focus to Play and draws its ring (web's frame has none).
    // So Down is sent only when the seek slider is not in the tree (it then just raises the controls).
    if (!/name="a11y\|slider\|0\|Seek"/.test(await fetchAppUi())) {
      await sendEcp("keypress/Down");
      await sleep(1500);
    }
    playerShot = true;
  };

  const safeRoute = async (path) => {
    if (path.startsWith("/player/") && process.env.ROKU_PARITY_PLAYER_FRAME === "1" && artEnabled) { await openPlayerControls(); return; }
    if (path === "/player" || path.startsWith("/player/")) throw new Error("Roku parity driver refuses player routes");
    if (/^\/(movies|series)\/[^/?]+$/.test(path)) { await openDetailRoute(path); return; }
    const entry = exactSuiteScreen(path);
    if (!entry || !SAFE_SCREENS.has(entry.id) || entry.open) throw new Error(`Roku suite route is unsupported: ${path}`);
    await toHome();
    if (entry.id === "filters") {
      const filtersTrace = [];
      const snapshotFiltersState = () => ({
        screen: parityState.screen,
        browse: parityState.browse,
        drawerSource: parityState.drawerSource,
        focus: parityState.focus,
      });
      const traceFilterKey = async (key, send = () => press(key)) => {
        const from = snapshotFiltersState();
        await send();
        appendSafeRouteTransition(filtersTrace, from, key, snapshotFiltersState());
      };
      const traceFailure = (reason) => `${reason}; Filters route trail=${JSON.stringify(filtersTrace)}; last=${JSON.stringify(safeRouteSnapshot(snapshotFiltersState()))}`;
      try {
        const beforeBrowseScreenSeq = screenSeq;
        const beforeBrowseFocusSeq = focusSeq;
        await traceFilterKey("left");
        for (let i = 0; i < 12; i += 1) await traceFilterKey("down");
        for (let i = 0; i < 6; i += 1) await traceFilterKey("up");
        await traceFilterKey("select");
        await waitFor(
          () => hasFreshBrowseFocus(parityState, "movie", beforeBrowseScreenSeq, beforeBrowseFocusSeq),
          "fresh Movies grid focus before opening Filters",
          30000,
        );
        // The grid still loads its first page and artwork after it reports focus; Info pressed early is dropped.
        if (artEnabled) await waitForArt("movies");
        await sleep(1500);
        // The web path walks Right along the first row to Amber Thicket 3 before the Filters button, so its hero stays on that title.
        await traceFilterKey("right");
        await traceFilterKey("right");
        drawerSource = "filters";
        parityState.drawerSource = "filters";
        await traceFilterKey("info", async () => {
          await sendEcp("keypress/Info");
          await sleep(keyDelay);
        });
        await traceFilterKey("up");
        const beforeDrawerScreenSeq = screenSeq;
        await traceFilterKey("select");
        await waitFor(
          () => screen === "drawer" && screenSeq > beforeDrawerScreenSeq,
          "fresh Filters drawer screen",
          15000,
        );
      } catch (error) {
        throw new Error(traceFailure(error.message));
      }
    } else if (["calendar-month", "calendar-week", "calendar-agenda"].includes(entry.id)) {
      const targetView = entry.id.slice("calendar-".length);
      const beforeCalendarViewSeq = parityState.calendarViewSeq;
      const beforeCalendarFocusSeq = parityState.calendarFocusSeq;
      const beforeCalendarContentSeq = parityState.calendarContentSeq;
      await press("left");
      for (let i = 0; i < 12; i += 1) await press("down");
      await press("up");
      const beforeCalendarScreenSeq = screenSeq;
      await press("select");
      await waitFor(
        () => screenSeq > beforeCalendarScreenSeq
          && hasFreshCalendarView(parityState, "month", beforeCalendarViewSeq)
          && hasFreshCalendarFocus(parityState, beforeCalendarScreenSeq, beforeCalendarFocusSeq)
          && hasFreshCalendarContent(parityState, "month", beforeCalendarContentSeq),
        "fresh Calendar month content and focus",
        30000,
      );
      if (targetView !== "month") {
        const beforeTargetViewSeq = parityState.calendarViewSeq;
        const beforeTargetContentSeq = parityState.calendarContentSeq;
        const beforeTargetDialogSeq = parityState.eventSeq;
        const calendarTrace = [];
        const currentCalendarFocus = () => parityState.calendarFocus && parityState.calendarFocusRect
          ? { action: parityState.calendarFocus, rect: parityState.calendarFocusRect }
          : null;
        const traceFailure = (reason) => `${reason}; Calendar focus trail=${JSON.stringify(calendarTrace)}`;
        const sameFocus = (a, b) => !!a && !!b && a.action === b.action
          && a.rect.x === b.rect.x && a.rect.y === b.rect.y && a.rect.w === b.rect.w && a.rect.h === b.rect.h;
        const observeCalendarKey = async (key, { allowBoundary = false } = {}) => {
          const from = currentCalendarFocus();
          const beforeFocusSeq = parityState.calendarFocusSeq;
          await press(key);
          try {
            await waitFor(
              () => hasFreshCalendarFocus(parityState, beforeCalendarScreenSeq, beforeFocusSeq),
              `fresh Calendar focus after ${key}`,
              1800,
            );
          } catch (error) {
            assertDebug();
            const unchanged = currentCalendarFocus();
            if (allowBoundary && parityState.screen === "page" && parityState.page === "calendar"
                && parityState.screenSeq > beforeCalendarScreenSeq
                && parityState.calendarFocusSeq === beforeFocusSeq && sameFocus(from, unchanged)) {
              appendCalendarFocusTransition(calendarTrace, from, key, unchanged);
              return null;
            }
            throw new Error(traceFailure(`${error.message}; last observed focus=${JSON.stringify(unchanged)}`));
          }
          const to = currentCalendarFocus();
          appendCalendarFocusTransition(calendarTrace, from, key, to);
          const transitionError = calendarFocusTransitionError(from, key, to);
          if (transitionError) throw new Error(traceFailure(`${transitionError}: ${JSON.stringify({ from, key, to })}`));
          return to;
        };
        const initialFocus = currentCalendarFocus();
        if (!initialFocus) throw new Error(traceFailure("Calendar initial focus has no usable rectangle"));
        if (initialFocus.action === "cell") {
          let reachedBack = false;
          let reachedToday = false;
          let reachedTopBoundary = false;
          for (let step = 0; step < 32; step += 1) {
            const next = await observeCalendarKey("up", { allowBoundary: true });
            if (next === null) {
              reachedTopBoundary = true;
              break;
            }
            if (next.action === "cell") continue;
            // Up from a Sunday cell reaches Today (a control directly above wins, 17.10200 / #1269); Left twice is the range selector.
            if (next.action === "calToday") {
              reachedToday = true;
              break;
            }
            if (next.action === "back") {
              reachedBack = true;
              break;
            }
            throw new Error(traceFailure(`Calendar Up reached an unexpected control while finding Back: ${JSON.stringify(next)}`));
          }
          if (reachedToday) {
            for (let i = 0; i < 2; i += 1) await observeCalendarKey("left");
          } else if (!reachedBack && reachedTopBoundary) {
            let reachedLeftEdge = false;
            for (let leftStep = 0; leftStep < 32; leftStep += 1) {
              const decision = calendarCellLeftEdgeAction(currentCalendarFocus());
              if (decision === "unknown") throw new Error(traceFailure(`Calendar left edge is not proven by the focused rectangle: ${JSON.stringify(currentCalendarFocus())}`));
              if (decision === "edge") {
                reachedLeftEdge = true;
                break;
              }
              const left = await observeCalendarKey("left");
              if (left.action !== "cell") throw new Error(traceFailure(`Calendar left scan left the date row: ${JSON.stringify(left)}`));
            }
            if (!reachedLeftEdge) throw new Error(traceFailure("Calendar left scan did not reach a geometrically proven edge within its safe bound"));
            const back = await observeCalendarKey("up");
            if (back.action !== "back") throw new Error(traceFailure(`Calendar top-left Up did not focus Back: ${JSON.stringify(back)}`));
            reachedBack = true;
          }
          if (!reachedBack && !reachedToday) throw new Error(traceFailure(`Calendar did not reach Back within the bounded upward route: ${JSON.stringify(currentCalendarFocus())}`));
        } else if (initialFocus.action !== "back") {
          throw new Error(traceFailure(`Calendar route must start from a date cell or Back: ${JSON.stringify(initialFocus)}`));
        }

        const viaToday = currentCalendarFocus()?.action === "calView";
        for (let step = 0; step < (viaToday ? 0 : 5); step += 1) {
          const from = currentCalendarFocus();
          const next = await observeCalendarKey("right");
          if (!from || (step === 0 && from.action !== "back") || next.action !== "cell") {
            throw new Error(traceFailure(`Calendar Back-to-range path left the expected cell route at step ${step + 1}: ${JSON.stringify({ from, to: next })}`));
          }
        }
        let selector = viaToday ? currentCalendarFocus() : await observeCalendarKey("up");
        // With real day cells and chip stops the fifth Right can sit under Today; Left twice is the range selector from there.
        if (selector.action === "calToday") {
          for (let i = 0; i < 2; i += 1) selector = await observeCalendarKey("left");
        }
        if (selector.action !== "calView") {
          throw new Error(traceFailure(`Calendar measured Back + Right x5 + Up path did not focus the range selector: ${JSON.stringify(selector)}`));
        }
        await press("select");
        const targetIndex = ["month", "week", "agenda"].indexOf(targetView);
        for (let i = 0; i < targetIndex; i += 1) await press("down");
        await press("select");
        try {
          await waitFor(
            () => hasFreshCalendarView(parityState, targetView, beforeTargetViewSeq)
              && hasFreshCalendarContent(parityState, targetView, beforeTargetContentSeq)
              && hasFreshCalendarDialogClosure(parityState, beforeTargetDialogSeq),
            `fresh Calendar ${targetView} content with the view dialog closed`,
            15000,
          );
        } catch (error) {
          const diagnostics = calendarReadinessSnapshot(parityState, targetView, {
            viewSeq: beforeTargetViewSeq,
            contentSeq: beforeTargetContentSeq,
            dialogSeq: beforeTargetDialogSeq,
          });
          const reason = error?.message === `Roku did not reach fresh Calendar ${targetView} content with the view dialog closed`
            ? "timeout" : "interrupted";
          throw new Error(`Calendar ${targetView} readiness ${reason}; gates=${JSON.stringify(diagnostics)}`);
        }
        // The web captures rest on a header control: Today in the agenda, Filters in the week (Right x2 or Right x3, then Down x2).
        const rest = targetView === "agenda"
          ? { keys: ["right", "right"], action: "calToday" }
          : { keys: ["right", "right", "right", "down", "down"], action: "calFilters" };
        for (const key of rest.keys) {
          const beforeRestFocusSeq = parityState.calendarFocusSeq;
          await press(key);
          await waitFor(() => hasFreshCalendarFocus(parityState, beforeCalendarScreenSeq, beforeRestFocusSeq), `Calendar focus towards ${rest.action}`, 8000);
        }
        if (parityState.calendarFocus !== rest.action) throw new Error(`Calendar ${targetView} must rest on ${rest.action}, focus is ${parityState.calendarFocus}`);
      }
    } else {
      if (entry.id === "actions") drawerSource = "actions";
      parityState.drawerSource = drawerSource;
      for (const item of parseKeySequence(entry.keys)) {
        const wasBrowse = screen === "browse";
        await press(item.key, { long: item.long });
        if (env.ROKU_TRACE_KEYS) console.error(`key ${item.key}${item.long ? ":long" : ""} -> screen=${screen} browse=${browse} focus=${JSON.stringify(focus)}`);
        // Keys sent while the grid still loads are dropped (the actions route lost its Right and long press and captured the bare grid).
        if (!wasBrowse && screen === "browse") await waitForBrowseGrid();
      }
    }
    // A browse grid reports its route before the first page and artwork are in; a key pressed then is dropped, so a following
    // D-pad check starts one card short (movies-grid-right opened the first card instead of the third).
    if (screen === "browse") await waitForBrowseGrid();
    const actual = routeForState(screen, page, browse, drawerSource, parityState.calendarView, parityState.detailKind);
    const expectedRoute = entry.id === "calendar-agenda" ? "/calendar" : (entry.match ?? entry.route);
    if (actual !== expectedRoute) throw new Error(`Roku route ended on ${actual}; expected ${expectedRoute}`);
    lastRoute = actual;
  };

  return {
    async setDeterministicCapture() { throw new Error("Roku stable deterministic capture unsupported: the app has no clock or animation pinning hook"); },
    async captureBuildIdentity() { throw new Error("Roku stable build identity unsupported: deployed package digest is not exposed by this driver"); },
    async waitReady() { throw new Error("Roku stable deterministic capture unsupported: app readiness is not exposed as a capture signal"); },
    supports: { downloads: false, notifications: false, nowPlaying: false, "grouped-downloads": false },
    async start() {
      resetObservedState();
      const media = await sendEcp("query/media-player", "GET");
      const playerXml = await media.text();
      if (isActivePlayerResponse(playerXml)) throw new Error("Roku media player is active; refusing to interrupt it");
      try {
        await connectDebug();
        await sleep(700);
        if (screen === "playback") throw new Error("Roku is already on a player screen; refusing this non-player run");
      } finally {
        await closeDebug();
      }
    },
    async stop() { await closeDebug(); },
    async setTheme(theme) {
      if (!["dark", "light"].includes(theme)) throw new Error(`Roku parity theme unsupported: ${theme}`);
      await setThemeFromProfiles(theme);
    },
    async home() { await toHome(); },
    async key(name, { long = false } = {}) { await press(name, { long }); },
    async setCaptureTarget(id) { captureTarget = id; },
    async route(path) { await safeRoute(path); },
    async designRoute(path) { await openDesignRoute(path); },
    /** Raw ECP key, literal text (Lit_x) or an ordered key list for design states; returns after the key delay. */
    async designKeys(keys) { for (const k of keys) { await sendEcp(`keypress/${k}`); await sleep(keyDelay); } await sleep(1500); },
    /** The profile picker (cold launch, Device Test focused), for the design states of that screen. */
    async designProfiles() { await launchProfiles(); },
    async designHome() { await toHome(); },
    async designPlayer({ bare = false } = {}) {
      playerBare = false;
      await openPlayerControls();
      if (bare) {
        await sendEcp("input?parityControls=hide");
        await sleep(2500);
        playerBare = true;
      }
    },
    designScreenState() { return { screen, page, browse }; },
    async location() {
      assertDebug();
      if (screen === "playback") return "/player/unsupported";
      const current = routeForState(screen, page, browse, drawerSource, parityState.calendarView, parityState.detailKind);
      if (current) lastRoute = current;
      return lastRoute;
    },
    async focused() { assertDebug(); return focus; },
    async screenshot(file) {
      assertDebug();
      if (!out) throw new Error("suite runner output path is required");
      if (!screen || (["pairing", "status"].includes(screen) && !(screen === "pairing" && allowPairingShot))) throw new Error(`Roku screenshot refused on ${screen || "unknown"} screen`);
      if (screen === "playback" && !playerShot) throw new Error("Roku parity driver refuses player screenshots");
      if (artEnabled && screen === "home") { await waitForArt("home"); await sleep(1000); }
      if (artEnabled && screen === "browse" && ["movie", "movies"].includes(browse)) await waitForArt("movies");
      if (artEnabled && screen === "browse" && browse === "series") await waitForArt("series");
      if (artEnabled && screen === "browse" && ["artist", "music"].includes(browse)) await waitForArt("music");
      if (artEnabled && screen === "page" && page === "calendar" && ["week", "agenda"].includes(parityState.calendarView)) await waitForArt("calendar");
      // A title page fetches its Similar Titles last: wait until the rail is on the page (up to 30 s) before the frame is taken.
      if (screen === "detail" && artEnabled && process.env.ROKU_PARITY_LAYOUT !== "0") {
        for (let i = 0; i < 10; i += 1) {
          if (/text="Titles"/.test(await fetchAppUi())) break; // the heading is set one Label per word
          await sleep(3000);
        }
      }
      // The player frame is taken only with the controls up and the progress fill at 2 s of 60 (59.33 px): the controls hide on their own
      // and a seek that did not land leaves another fill, so the measured tree is checked first and the state restored until it holds.
      const playerHeld = (xml) => /name="a11y\|slider\|0\|Seek"/.test(xml) && /name="playerProgressFill"[^>]*bounds="\{70, 933, 59\.\d+, 6\}"|bounds="\{70, 933, 59\.\d+, 6\}"[^>]*name="playerProgressFill"/.test(xml);
      // A key press moves focus from the seek stop to Play and draws its ring (web's frame has no ring), so Down is sent only while the
      // controls are down (no seek slider in the tree); a wrong fill is fixed with the seek input alone.
      const sliderUp = (xml) => /name="a11y\|slider\|0\|Seek"/.test(xml);
      const focusRingUp = (xml) => /<Poster\b(?![^>]*visible="false")[^>]*uri="pkg:\/images\/round-outline-r25\.9\.png"[^>]*bounds="\{[\d.]+, 9\d\d/.test(xml) || /<Poster\b(?![^>]*visible="false")[^>]*bounds="\{[\d.]+, 9\d\d[^>]*uri="pkg:\/images\/round-outline-r25\.9\.png"/.test(xml);
      if (playerShot && !playerBare) {
        let held = false;
        for (let i = 0; i < 8 && !held; i += 1) {
          const xml = await fetchAppUi();
          if (playerHeld(xml)) { held = true; break; }
          if (!sliderUp(xml)) {
            await sendEcp("keypress/Down");
            await sleep(1500);
            if (playerHeld(await fetchAppUi())) { held = true; break; }
          }
          seekAt = -1;
          await sendEcp("input?paritySeek=2000");
          await sleep(3000);
        }
        if (held && focusRingUp(await fetchAppUi())) throw new Error("Roku player shows a focus ring; the web frame has none");
        if (!held) throw new Error("Roku player controls were not up at 2.000 s");
      }
      // Settle: take the frame only when two consecutive frames are identical (animations, focus glide and art loads finished).
      let { jpeg, generation } = captureFrame();
      // Three identical frames over 2.1 s: a focus glide or caption animation that is still moving shows up as a difference.
      let steady = 0;
      for (let i = 0; i < 14 && steady < 3; i += 1) {
        await sleep(700);
        const next = captureFrame();
        steady = next.jpeg.equals(jpeg) ? steady + 1 : 0;
        jpeg = next.jpeg; generation = next.generation;
      }
      mkdirSync(dirname(resolve(file)), { recursive: true });
      const png = pngFromJpeg(jpeg);
      if (png.length < 24 || png.readUInt32BE(16) !== 1920 || png.readUInt32BE(20) !== 1080) {
        throw new Error("Roku screenshot was not a 1920x1080 frame");
      }
      writeFileSync(file, png);
      writeFileSync(`${file}.capture.json`, JSON.stringify({
        captured_at: new Date().toISOString(),
        screenshot_generation: generation,
        screen_seq: screenSeq,
        focus_seq: focusSeq,
        screen,
        page,
        browse,
        route: routeForState(screen, page, browse, drawerSource, parityState.calendarView, parityState.detailKind),
        focus,
      }, null, 2));
      // The layout document (docs/parity/LAYOUT.md) of the screen just captured: same state as the screenshot.
      if (artEnabled && process.env.ROKU_PARITY_LAYOUT !== "0") {
        const appUi = await fetchAppUi();
        if (playerShot && !playerBare && !playerHeld(appUi)) throw new Error("Roku player controls changed during the capture");
        writeFileSync(`${file}.appui.xml`, appUi); // the measured tree, kept so the export can be redone offline
        const themeDir = dirname(resolve(file));
        const id = resolve(file).split("/").pop().replace(/\.png$/, "");
        // The artwork is fetched the way the app loads it (its client headers plus a bearer token), so the asset alpha is measured, not
        // guessed; what was observed is kept next to the tree (no secret in it) so the decision can be replayed.
        const evidence = await httpAssetEvidence(appUi, fetch, await artHeaders());
        writeFileSync(`${file}.assets.json`, JSON.stringify(evidence, null, 1));
        const doc = buildLayoutDocument(appUi, { screen: id, theme: themeDir.split("/").pop(), clockPinned: pinArg !== "", assetOpacity: assetOpacityMap(evidence) });
        const layoutDir = resolve(themeDir, "..", "layout", themeDir.split("/").pop());
        mkdirSync(layoutDir, { recursive: true });
        writeFileSync(resolve(layoutDir, `${id}.json`), JSON.stringify(doc, null, 1));
      }
      if (playerShot) { // leave the player so the next screen starts from the channel's own screens
        playerShot = false;
        playerBare = false;
        await sendEcp("keypress/Back");
        await sleep(2500);
        await sendEcp("keypress/Back");
        await sleep(1500);
      }
    },
    async download() { throw new Error("Roku parity driver does not support Downloads"); },
    async cleanupDownloads() {},
    async playerReady() { throw new Error("Roku parity driver refuses player checks"); },
    async play() { throw new Error("Roku parity driver refuses playback and performance checks"); },
  };
}
