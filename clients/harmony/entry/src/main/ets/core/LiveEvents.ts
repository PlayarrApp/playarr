// core/LiveEvents.ts
//
// Pure, Linux-testable live events client logic for `GET /api/v1/events`
// (`docs/architecture/live-events.md`). Uses flat interfaces and explicit
// string tags so ArkTS strict mode compiles cleanly with zero union-narrowing
// pitfalls. No ArkUI, no @kit./@ohos. imports, no `/api/` literals (those live
// exclusively in `core/Endpoints.ts`).

export const DEFAULT_RETENTION_MS: number = 10 * 60 * 1000;
export const DEFAULT_HEARTBEAT_MS: number = 15 * 1000;
export const BACKOFF_BASE_MS: number = 1000;
export const BACKOFF_MAX_MS: number = 30000;
export const STABLE_AFTER_MS: number = 60000;
export const PHONE_POLL_INTERVAL_MS: number = 30000;
export const TV_POLL_INTERVAL_MS: number = 60000;

export const LIVE_STATE_IDLE: string = "idle";
export const LIVE_STATE_CONNECTING: string = "connecting";
export const LIVE_STATE_CONNECTED: string = "connected";
export const LIVE_STATE_RECONNECTING: string = "reconnecting";
export const LIVE_STATE_UNSUPPORTED: string = "unsupported";

export interface SseFrame {
  id: string | null;
  event: string;
  data: string;
}

export interface LiveEvent {
  kind: string; // "ready" | "change" | "resync"
  seq: number;
  retentionMs: number;
  heartbeatMs: number;
  maxAgeMs: number;
  serverTimeMs: number;
  eventType: string;
  entity: string;
  id: string | null;
  changed: string[];
  at: number;
  reason: string | null;
}

export interface LiveInvalidation {
  area: string;
  key: string | null;
}

export interface LiveStreamOpenHandle {
  cancel(): void;
}

export interface LiveStreamCallbacks {
  onOpen(status: number, contentType: string | null): void;
  onChunk(chunk: string): void;
  onEnd(cleanClose: boolean): void;
}

export interface LiveStreamTransport {
  open(lastEventId: number | null, callbacks: LiveStreamCallbacks): LiveStreamOpenHandle;
}

export interface LiveEventsCoordinatorOptions {
  transport: LiveStreamTransport;
  pollIntervalMs?: number;
  now?: () => number;
  random?: () => number;
  scheduleTimer?: (fn: () => void, delayMs: number) => number;
  clearTimer?: (handle: number) => void;
  onState?: (state: string) => void;
  onInvalidations?: (items: LiveInvalidation[]) => void;
  onResync?: () => void;
}

/**
 * Incremental Server-Sent Events parser. Handles arbitrary chunk boundaries,
 * CRLF / LF / CR line endings (including CR/LF split across chunks), comment
 * lines (heartbeats), `id:` (rejecting NUL), `event:`, and multi-line `data:`.
 */
export class SseParser {
  private lineBuffer: string = "";
  private skipLeadingLf: boolean = false;
  private currentEvent: string = "message";
  private currentId: string | null = null;
  private dataLines: string[] = [];

  public feed(chunk: string): SseFrame[] {
    const frames: SseFrame[] = [];
    for (let i = 0; i < chunk.length; i++) {
      const ch = chunk.charAt(i);
      if (this.skipLeadingLf) {
        this.skipLeadingLf = false;
        if (ch === "\n") {
          continue;
        }
      }
      if (ch === "\n" || ch === "\r") {
        if (ch === "\r") {
          this.skipLeadingLf = true;
        }
        const completed = this.endOfLine();
        if (completed !== null) {
          frames.push(completed);
        }
      } else {
        this.lineBuffer += ch;
      }
    }
    return frames;
  }

  public reset(): void {
    this.lineBuffer = "";
    this.skipLeadingLf = false;
    this.currentEvent = "message";
    this.currentId = null;
    this.dataLines = [];
  }

  private endOfLine(): SseFrame | null {
    const text = this.lineBuffer;
    this.lineBuffer = "";
    if (text.length === 0) {
      let frame: SseFrame | null = null;
      if (this.dataLines.length > 0) {
        frame = {
          id: this.currentId,
          event: this.currentEvent.length > 0 ? this.currentEvent : "message",
          data: this.dataLines.join("\n"),
        };
      }
      this.currentEvent = "message";
      this.currentId = null;
      this.dataLines = [];
      return frame;
    }
    if (text.charAt(0) === ":") {
      return null;
    }
    const colonIdx = text.indexOf(":");
    const field = colonIdx === -1 ? text : text.substring(0, colonIdx);
    let value = colonIdx === -1 ? "" : text.substring(colonIdx + 1);
    if (value.length > 0 && value.charAt(0) === " ") {
      value = value.substring(1);
    }
    if (field === "event") {
      this.currentEvent = value;
    } else if (field === "id") {
      if (value.indexOf("\u0000") === -1) {
        this.currentId = value;
      }
    } else if (field === "data") {
      this.dataLines.push(value);
    }
    return null;
  }
}

interface RawLivePayload {
  seq?: number;
  retention_ms?: number;
  heartbeat_ms?: number;
  max_age_ms?: number;
  server_time_ms?: number;
  type?: string;
  entity?: string;
  id?: string | null;
  changed?: string[];
  at?: number;
  reason?: string;
}

function parseSeq(idText: string | null, fallback: number | undefined): number {
  if (idText !== null) {
    const trimmed = idText.trim();
    if (trimmed.length > 0) {
      const parsed = Number(trimmed);
      if (Number.isFinite(parsed) && parsed >= 0) {
        return Math.floor(parsed);
      }
    }
  }
  if (fallback !== undefined && Number.isFinite(fallback) && fallback >= 0) {
    return Math.floor(fallback);
  }
  return 0;
}

/** Decodes an `SseFrame` into a flat `LiveEvent`, or `null` if unknown/malformed. */
export function parseLiveEvent(frame: SseFrame): LiveEvent | null {
  let payload: RawLivePayload;
  try {
    payload = JSON.parse(frame.data) as RawLivePayload;
  } catch {
    return null;
  }
  if (payload === null || typeof payload !== "object") {
    return null;
  }
  const seq = parseSeq(frame.id, payload.seq);

  if (frame.event === "ready") {
    const retentionMs = (typeof payload.retention_ms === "number" && payload.retention_ms > 0)
      ? payload.retention_ms
      : DEFAULT_RETENTION_MS;
    const heartbeatMs = (typeof payload.heartbeat_ms === "number" && payload.heartbeat_ms > 0)
      ? payload.heartbeat_ms
      : DEFAULT_HEARTBEAT_MS;
    const maxAgeMs = (typeof payload.max_age_ms === "number" && payload.max_age_ms > 0)
      ? payload.max_age_ms
      : 300000;
    const serverTimeMs = (typeof payload.server_time_ms === "number") ? payload.server_time_ms : 0;
    return {
      kind: "ready",
      seq: seq,
      retentionMs: retentionMs,
      heartbeatMs: heartbeatMs,
      maxAgeMs: maxAgeMs,
      serverTimeMs: serverTimeMs,
      eventType: "",
      entity: "",
      id: null,
      changed: [],
      at: 0,
      reason: null,
    };
  }

  if (frame.event === "change") {
    if (typeof payload.type !== "string" || typeof payload.entity !== "string") {
      return null;
    }
    const changedList: string[] = Array.isArray(payload.changed) ? payload.changed : [];
    const entityId: string | null = (typeof payload.id === "string" && payload.id.length > 0) ? payload.id : null;
    const atMs = (typeof payload.at === "number") ? payload.at : 0;
    return {
      kind: "change",
      seq: seq,
      retentionMs: DEFAULT_RETENTION_MS,
      heartbeatMs: DEFAULT_HEARTBEAT_MS,
      maxAgeMs: 300000,
      serverTimeMs: 0,
      eventType: payload.type,
      entity: payload.entity,
      id: entityId,
      changed: changedList,
      at: atMs,
      reason: null,
    };
  }

  if (frame.event === "resync") {
    const reasonText: string | null = (typeof payload.reason === "string") ? payload.reason : null;
    return {
      kind: "resync",
      seq: seq,
      retentionMs: DEFAULT_RETENTION_MS,
      heartbeatMs: DEFAULT_HEARTBEAT_MS,
      maxAgeMs: 300000,
      serverTimeMs: 0,
      eventType: "",
      entity: "",
      id: null,
      changed: [],
      at: 0,
      reason: reasonText,
    };
  }

  return null;
}

/** Maps a `change` frame into consumer invalidation areas (`docs/architecture/live-events.md`). */
export function mapChangeToInvalidations(event: LiveEvent): LiveInvalidation[] {
  const isBulk = event.changed.indexOf("bulk") !== -1;
  const isWildcard = event.entity === "*" || event.id === null || event.id === "" || isBulk;
  const key: string | null = isWildcard ? null : event.id;

  if (event.eventType === "watch") {
    return [{ area: "progress", key: key }];
  }
  if (event.eventType === "library") {
    return [{ area: "catalog", key: key }];
  }
  if (event.eventType === "calendar") {
    return [{ area: "calendar", key: key }];
  }
  if (event.eventType === "playlist") {
    return [{ area: "playlists", key: key }];
  }
  if (event.eventType === "watchlist") {
    return [{ area: "watchlist", key: key }];
  }
  if (event.eventType === "download") {
    return [{ area: "downloads", key: key }];
  }
  if (event.eventType === "household") {
    return [{ area: "household", key: key }];
  }
  if (event.eventType === "account") {
    if (event.entity === "server_group") {
      return [{ area: "serverGroup", key: null }];
    }
    return [
      { area: "account", key: null },
      { area: "household", key: null },
      { area: "catalog", key: null },
    ];
  }
  if (event.eventType === "admin") {
    return [{ area: "admin", key: key }];
  }
  return [];
}

/** Pure: `true` when HTTP status and `Content-Type` describe a real SSE stream. */
export function isEventStreamResponse(status: number, contentType: string | null): boolean {
  if (status !== 200 || contentType === null) {
    return false;
  }
  const semi = contentType.indexOf(";");
  const mime = (semi === -1 ? contentType : contentType.substring(0, semi)).trim().toLowerCase();
  return mime === "text/event-stream";
}

/**
 * Decides when a streaming response may be reported. The header event carries no status code, only the final result of the
 * request does. An SSE content type means the stream is live and is reported as 200 at once; any other response waits for the
 * real status, so a 401 or a proxy's 502 page is never mistaken for an older server.
 */
export class LiveResponseGate {
  private contentTypeValue: string | null = null;
  private reportedValue: boolean = false;

  /** Records the headers. `true` when the caller must report status 200 now. */
  public onHeaders(contentType: string | null): boolean {
    if (this.reportedValue) {
      return false;
    }
    this.contentTypeValue = contentType;
    if (!isEventStreamResponse(200, contentType)) {
      return false;
    }
    this.reportedValue = true;
    return true;
  }

  /** The real status arrived. `true` when the caller must report it (nothing reported yet, or 200 was wrong). */
  public onFinalStatus(status: number): boolean {
    const report = !this.reportedValue || status !== 200;
    this.reportedValue = true;
    return report;
  }

  /** Whether the end of the body may close the stream now; `false` means the real status is still to come. */
  public mayEnd(): boolean {
    return this.reportedValue;
  }

  public contentType(): string | null {
    return this.contentTypeValue;
  }
}

/** The part of the live-events service that `LiveEventsGate` drives. */
export interface LiveEventsSwitch {
  setActive(active: boolean): void;
  reset(): void;
}

/** Live events run only while the app is in the foreground AND a session exists; a new session starts from a clean cursor. */
export class LiveEventsGate {
  private readonly target: LiveEventsSwitch;
  private foreground: boolean = false;
  private signedIn: boolean = false;

  constructor(target: LiveEventsSwitch) {
    this.target = target;
  }

  public setForeground(foreground: boolean): void {
    this.foreground = foreground;
    this.target.setActive(this.foreground && this.signedIn);
  }

  /** The session was established, replaced or cleared. */
  public sessionChanged(signedIn: boolean): void {
    this.signedIn = signedIn;
    if (!signedIn) {
      this.target.setActive(false);
      this.target.reset();
      return;
    }
    this.target.reset();
    this.target.setActive(this.foreground);
  }
}

/** Transient statuses retry with backoff; anything else non-SSE means an older server. */
export function isTransientLiveStatus(status: number): boolean {
  return status === 401 || status === 403 || status === 408 || status === 425 || status === 429 || status >= 500;
}

/** Reconnect backoff: 1 s, 2 s, 4 s ... capped at 30 s with downward jitter. */
export function backoffDelayMs(attempt: number, randomValue: number): number {
  const exp = Math.min(Math.max(attempt - 1, 0), 20);
  const base = Math.min(BACKOFF_MAX_MS, BACKOFF_BASE_MS * Math.pow(2, exp));
  const clamped = Math.min(Math.max(randomValue, 0), 1);
  return Math.floor(base * (0.75 + 0.25 * clamped));
}

/** Copies base headers and attaches SSE `Accept`, `Cache-Control` and optional `Last-Event-ID`. */
export function buildLiveEventHeaders(baseHeaders: Map<string, string>, lastEventId: number | null): Map<string, string> {
  const headers = new Map<string, string>();
  baseHeaders.forEach((value: string, key: string): void => {
    headers.set(key, value);
  });
  headers.set("Accept", "text/event-stream");
  headers.set("Cache-Control", "no-cache");
  if (lastEventId !== null && lastEventId > 0) {
    headers.set("Last-Event-ID", String(Math.floor(lastEventId)));
  }
  return headers;
}

/** Foreground/sign-in-scoped reconnecting subscription coordinator. */
export class LiveEventsCoordinator {
  private readonly transport: LiveStreamTransport;
  private readonly pollIntervalMs: number;
  private readonly nowFn: () => number;
  private readonly randomFn: () => number;
  private readonly scheduleTimerFn: (fn: () => void, delayMs: number) => number;
  private readonly clearTimerFn: (handle: number) => void;
  private readonly onStateFn: ((state: string) => void) | null;
  private readonly onInvalidationsFn: ((items: LiveInvalidation[]) => void) | null;
  private readonly onResyncFn: (() => void) | null;

  private stateValue: string = LIVE_STATE_IDLE;
  private active: boolean = false;
  private lastEventIdValue: number | null = null;
  private retentionMs: number = DEFAULT_RETENTION_MS;
  private hiddenAtMs: number | null = null;
  private attempt: number = 0;
  private connectedAtMs: number = 0;
  private needsResyncOnReconnect: boolean = false;
  private activeHandle: LiveStreamOpenHandle | null = null;
  private reconnectTimer: number | null = null;
  private pollTimer: number | null = null;
  private connectionToken: number = 0;

  constructor(options: LiveEventsCoordinatorOptions) {
    this.transport = options.transport;
    this.pollIntervalMs = options.pollIntervalMs !== undefined ? options.pollIntervalMs : PHONE_POLL_INTERVAL_MS;
    this.nowFn = options.now !== undefined ? options.now : (): number => Date.now();
    this.randomFn = options.random !== undefined ? options.random : (): number => Math.random();
    this.scheduleTimerFn = options.scheduleTimer !== undefined
      ? options.scheduleTimer
      : (fn: () => void, delayMs: number): number => Number(setTimeout(fn, delayMs));
    this.clearTimerFn = options.clearTimer !== undefined
      ? options.clearTimer
      : (handle: number): void => { clearTimeout(handle); };
    this.onStateFn = options.onState !== undefined ? options.onState : null;
    this.onInvalidationsFn = options.onInvalidations !== undefined ? options.onInvalidations : null;
    this.onResyncFn = options.onResync !== undefined ? options.onResync : null;
  }

  public getState(): string {
    return this.stateValue;
  }

  public getLastEventId(): number | null {
    return this.lastEventIdValue;
  }

  public setActive(next: boolean): void {
    if (next === this.active) {
      return;
    }
    this.active = next;
    if (!next) {
      this.stopConnection();
      this.hiddenAtMs = this.nowFn();
      this.setState(LIVE_STATE_IDLE);
      return;
    }
    if (this.hiddenAtMs !== null) {
      if (this.nowFn() - this.hiddenAtMs > this.retentionMs) {
        this.lastEventIdValue = null;
        this.emitResync();
      }
      this.hiddenAtMs = null;
    }
    this.attempt = 0;
    this.connect();
  }

  public reset(): void {
    this.stopConnection();
    this.lastEventIdValue = null;
    this.retentionMs = DEFAULT_RETENTION_MS;
    this.hiddenAtMs = null;
    this.attempt = 0;
    this.needsResyncOnReconnect = false;
    if (this.active) {
      this.connect();
    } else {
      this.setState(LIVE_STATE_IDLE);
    }
  }

  public dispose(): void {
    this.active = false;
    this.stopConnection();
    this.setState(LIVE_STATE_IDLE);
  }

  private setState(next: string): void {
    if (this.stateValue === next) {
      return;
    }
    this.stateValue = next;
    this.syncPolling();
    if (this.onStateFn !== null) {
      this.onStateFn(next);
    }
  }

  private syncPolling(): void {
    const wanted = this.active && this.stateValue !== LIVE_STATE_CONNECTED;
    if (wanted && this.pollTimer === null) {
      this.scheduleNextPoll();
    } else if (!wanted && this.pollTimer !== null) {
      this.clearTimerFn(this.pollTimer);
      this.pollTimer = null;
    }
  }

  private scheduleNextPoll(): void {
    if (!this.active || this.stateValue === LIVE_STATE_CONNECTED) {
      this.pollTimer = null;
      return;
    }
    this.pollTimer = this.scheduleTimerFn((): void => {
      this.pollTimer = null;
      if (!this.active || this.stateValue === LIVE_STATE_CONNECTED) {
        return;
      }
      this.emitResync();
      this.scheduleNextPoll();
    }, this.pollIntervalMs);
  }

  private emitResync(): void {
    if (this.onResyncFn !== null) {
      this.onResyncFn();
    }
  }

  private clearReconnect(): void {
    if (this.reconnectTimer !== null) {
      this.clearTimerFn(this.reconnectTimer);
      this.reconnectTimer = null;
    }
  }

  private stopConnection(): void {
    this.connectionToken++;
    this.clearReconnect();
    if (this.pollTimer !== null) {
      this.clearTimerFn(this.pollTimer);
      this.pollTimer = null;
    }
    const handle = this.activeHandle;
    this.activeHandle = null;
    this.connectedAtMs = 0;
    if (handle !== null) {
      handle.cancel();
    }
  }

  private connect(): void {
    if (!this.active || this.activeHandle !== null) {
      return;
    }
    const token = ++this.connectionToken;
    const parser = new SseParser();
    let openedStream = false;
    let decided = false;
    let ended = false;

    this.setState(LIVE_STATE_CONNECTING);

    const handle = this.transport.open(this.lastEventIdValue, {
      onOpen: (status: number, contentType: string | null): void => {
        if (token !== this.connectionToken || !this.active) {
          return;
        }
        decided = true;
        if (isEventStreamResponse(status, contentType)) {
          openedStream = true;
          this.connectedAtMs = this.nowFn();
          this.setState(LIVE_STATE_CONNECTED);
          return;
        }
        ended = true;
        const currentHandle = this.activeHandle;
        this.activeHandle = null;
        if (currentHandle !== null) {
          currentHandle.cancel();
        }
        if (isTransientLiveStatus(status)) {
          this.scheduleReconnect(false);
        } else {
          this.setState(LIVE_STATE_UNSUPPORTED);
        }
      },
      onChunk: (chunk: string): void => {
        if (token !== this.connectionToken || !this.active || !openedStream) {
          return;
        }
        const frames = parser.feed(chunk);
        for (let i = 0; i < frames.length; i++) {
          const event = parseLiveEvent(frames[i]);
          if (event === null) {
            continue;
          }
          if (this.lastEventIdValue === null || event.seq > this.lastEventIdValue) {
            this.lastEventIdValue = event.seq;
          }
          if (event.kind === "ready") {
            this.retentionMs = event.retentionMs;
            if (this.needsResyncOnReconnect) {
              this.needsResyncOnReconnect = false;
              this.emitResync();
            }
          } else if (event.kind === "change") {
            const invalidations = mapChangeToInvalidations(event);
            if (invalidations.length > 0 && this.onInvalidationsFn !== null) {
              this.onInvalidationsFn(invalidations);
            }
          } else if (event.kind === "resync") {
            this.emitResync();
          }
        }
      },
      onEnd: (cleanClose: boolean): void => {
        if (token !== this.connectionToken || !this.active) {
          return;
        }
        ended = true;
        this.activeHandle = null;
        const upMs = openedStream && this.connectedAtMs > 0 ? this.nowFn() - this.connectedAtMs : 0;
        this.connectedAtMs = 0;
        if (!decided) {
          this.scheduleReconnect(false);
          return;
        }
        if (upMs >= STABLE_AFTER_MS) {
          this.attempt = 0;
        }
        if (cleanClose && upMs >= STABLE_AFTER_MS) {
          this.setState(LIVE_STATE_CONNECTING);
          this.reconnectTimer = this.scheduleTimerFn((): void => {
            this.reconnectTimer = null;
            this.connect();
          }, 0);
          return;
        }
        this.scheduleReconnect(cleanClose);
      },
    });
    if (!ended && token === this.connectionToken && this.active && this.stateValue !== LIVE_STATE_UNSUPPORTED) {
      this.activeHandle = handle;
    } else if (!ended) {
      handle.cancel();
    }
  }

  private scheduleReconnect(_cleanClose: boolean): void {
    this.clearReconnect();
    if (!this.active) {
      return;
    }
    this.attempt++;
    this.needsResyncOnReconnect = true;
    this.setState(LIVE_STATE_RECONNECTING);
    const delayMs = backoffDelayMs(this.attempt, this.randomFn());
    this.reconnectTimer = this.scheduleTimerFn((): void => {
      this.reconnectTimer = null;
      this.connect();
    }, delayMs);
  }
}
