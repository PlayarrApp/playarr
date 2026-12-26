/**
 * Delivers watch positions to the server without losing or reordering them.
 *
 *  - One request per title at a time, always the newest position next, and each says when it happened on the server's
 *    clock: a slow or repeated heartbeat can never overwrite the final save of the same title, and a position that was
 *    stuck here can never overwrite newer progress from another device.
 *  - A save the network dropped is retried with a backoff until the server answers. Every unsaved position is also kept
 *    in storage, so it survives the OS killing the backgrounded app and goes out on the next start.
 *  - A position belongs to the profile that watched it. It is never sent under another one.
 */
import {ApiError, type ApiClient} from '@playarr-tv/api-client';
import {TokenStore, decodeAccessTokenUserId} from '@playarr-tv/device-auth';
import {clientForProfile} from '../api/client';
import {serverClockOffsetMs} from './serverClock';

const STORAGE_KEY = 'playarr.pendingWatchProgress.v1';
const RETRY_DELAYS_MS = [2_000, 5_000, 15_000, 30_000, 60_000] as const;
/** A request that never settles must not block the saves behind it. */
const REQUEST_TIMEOUT_MS = 15_000;
/** Older than this, a position no longer happened "now". */
const FRESH_MS = 5_000;

export interface ProgressPosition {
  positionMs: number;
  durationMs: number;
  completed: boolean;
}

interface Entry extends ProgressPosition {
  mediaFileId: string;
  /** The profile that watched it; null when the session names none. */
  scope: string | null;
  /** Device clock, epoch ms. */
  at: number;
  /** Server clock minus device clock at that moment, when it was known. Kept with the entry: the next run starts without it. */
  clockOffsetMs?: number | null;
  /** The session is over: screens showing this title's progress must read it again once this is saved. */
  final: boolean;
  /** An attempt to send it has failed (or an earlier run left it behind), so "now" is no longer when it happened. */
  late?: boolean;
}

interface Slot {
  next: Entry | null;
  sending: Entry | null;
  failures: number;
  timer: ReturnType<typeof setTimeout> | null;
  waiters: {at: Entry; resolve: () => void}[];
}

export interface ProgressWriter {
  /** Resolves once this position (or a newer one of the same title) is stored, or the server refused it for good. */
  save(mediaFileId: string, position: ProgressPosition, options?: {final?: boolean}): Promise<void>;
  /** The newest position of this title the server has not confirmed yet, and when it happened, on the server's clock as far as that is known. */
  pending(mediaFileId: string): (ProgressPosition & {occurredAtMs: number}) | null;
  /** Sends everything unsaved now, rather than at its next retry. */
  flush(): void;
}

const savedListeners = new Set<() => void>();

/** Calls `listener` whenever a finished session's progress has reached the server. Returns the unsubscribe (stable, so it fits `useAsyncData`'s `subscribe`). */
export function onProgressSaved(listener: () => void): () => void {
  savedListeners.add(listener);
  return () => {
    savedListeners.delete(listener);
  };
}

function isEntry(value: unknown): value is Entry {
  if (!value || typeof value !== 'object') return false;
  const entry = value as Record<string, unknown>;
  return (
    typeof entry.mediaFileId === 'string' &&
    (entry.scope === null || typeof entry.scope === 'string') &&
    Number.isFinite(entry.positionMs) &&
    Number.isFinite(entry.durationMs) &&
    Number.isFinite(entry.at) &&
    typeof entry.completed === 'boolean' &&
    typeof entry.final === 'boolean'
  );
}

/** The server understood the request and will never accept it (the file is gone, or this profile may not see it). */
function isRefused(error: unknown): boolean {
  return error instanceof ApiError && error.status >= 400 && error.status < 500 && ![401, 408, 429].includes(error.status);
}

function withTimeout<T>(work: Promise<T>, ms: number): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('watch progress request timed out')), ms);
    work.then(resolve, reject).finally(() => clearTimeout(timer));
  });
}

function currentScope(): string | null {
  const session = new TokenStore().get();
  return (session && decodeAccessTokenUserId(session.accessToken)) ?? null;
}

const storage = (): Storage | undefined => (typeof globalThis.localStorage === 'undefined' ? undefined : globalThis.localStorage);
const keyOf = (scope: string | null, mediaFileId: string): string => `${scope ?? ''}|${mediaFileId}`;

function readStored(): Entry[] {
  try {
    const parsed: unknown = JSON.parse(storage()?.getItem(STORAGE_KEY) ?? '[]');
    return Array.isArray(parsed) ? parsed.filter(isEntry) : [];
  } catch {
    return [];
  }
}

/** Replaces (or removes) the stored position of one title, leaving the others alone. */
function store(key: string, entry: Entry | null): void {
  try {
    const rest = readStored().filter((other) => keyOf(other.scope, other.mediaFileId) !== key);
    const all = entry ? [...rest, entry] : rest;
    if (all.length > 0) storage()?.setItem(STORAGE_KEY, JSON.stringify(all));
    else storage()?.removeItem(STORAGE_KEY);
  } catch {
    // Without storage the position still goes out from memory.
  }
}

export interface ProgressWriterOptions {
  /** Sends one position as the given profile, and as no other. */
  send: (scope: string | null, mediaFileId: string, update: Parameters<ApiClient['updateWatchProgress']>[1]) => ReturnType<ApiClient['updateWatchProgress']>;
  /** Server clock minus device clock, or null while unknown. */
  clockOffsetMs: () => number | null;
  /** The signed-in profile. */
  scope?: () => string | null;
}

export function createProgressWriter({send, clockOffsetMs, scope = currentScope}: ProgressWriterOptions): ProgressWriter {
  const slots = new Map<string, Slot>();
  /** Server time of the last position of each title this writer stored. */
  const storedAt = new Map<string, number>();

  /** When it happened, on the clock the server orders by. Undefined lets the server say "now", which only fits a fresh position. */
  function occurredAt(key: string, entry: Entry): string | undefined {
    const offset = entry.clockOffsetMs ?? clockOffsetMs();
    if (offset === null) return entry.late || Date.now() - entry.at > FRESH_MS ? new Date(entry.at).toISOString() : undefined;
    // The offset is an estimate: it must never put a position before the one this writer stored ahead of it.
    return new Date(Math.max(entry.at + offset, (storedAt.get(key) ?? -1) + 1)).toISOString();
  }

  function slotFor(key: string): Slot {
    let slot = slots.get(key);
    if (!slot) {
      slot = {next: null, sending: null, failures: 0, timer: null, waiters: []};
      slots.set(key, slot);
    }
    return slot;
  }

  function done(key: string, slot: Slot, entry: Entry): void {
    slot.failures = 0;
    if (!slot.next) store(key, null);
    const reached = slot.waiters.filter((waiter) => waiter.at === entry);
    slot.waiters = slot.waiters.filter((waiter) => waiter.at !== entry);
    for (const waiter of reached) waiter.resolve();
    if (!slot.next && slot.waiters.length === 0) slots.delete(key);
  }

  function pump(key: string, slot: Slot): void {
    const entry = slot.next;
    if (slot.sending || !entry || entry.scope !== scope()) return;
    if (slot.timer) clearTimeout(slot.timer);
    slot.timer = null;
    slot.next = null;
    slot.sending = entry;
    const update = {
      positionMs: entry.positionMs,
      durationMs: entry.durationMs,
      completed: entry.completed,
      occurredAt: occurredAt(key, entry),
    };
    withTimeout(send(entry.scope, entry.mediaFileId, update), REQUEST_TIMEOUT_MS).then(
      (stored) => {
        const serverTime = Date.parse(stored?.updated_at ?? '');
        // The answer is the row the server holds; it is another device's when that one is newer.
        if (Number.isFinite(serverTime) && stored.position_ms === entry.positionMs) storedAt.set(key, serverTime);
        slot.sending = null;
        done(key, slot, entry);
        if (entry.final) for (const listener of [...savedListeners]) listener();
        pump(key, slot);
      },
      (error: unknown) => {
        slot.sending = null;
        if (isRefused(error)) {
          done(key, slot, entry);
          pump(key, slot);
          return;
        }
        slot.failures += 1;
        entry.late = true;
        if (slot.next) supersede(slot, entry, slot.next);
        else slot.next = entry;
        slot.timer = setTimeout(() => {
          slot.timer = null;
          pump(key, slot);
        }, RETRY_DELAYS_MS[Math.min(slot.failures, RETRY_DELAYS_MS.length) - 1]);
      },
    );
  }

  /** `newer` stands in for `older`: whoever waits for the older position is served by the newer one. */
  function supersede(slot: Slot, older: Entry, newer: Entry): void {
    newer.final = newer.final || older.final;
    for (const waiter of slot.waiters) if (waiter.at === older) waiter.at = newer;
  }

  function flush(): void {
    for (const [key, slot] of [...slots]) pump(key, slot);
  }

  // What an earlier run could not deliver; the owner's first `flush()` sends it.
  for (const entry of readStored()) slotFor(keyOf(entry.scope, entry.mediaFileId)).next = {...entry, late: true};

  return {
    save(mediaFileId, position, options) {
      const entry: Entry = {...position, mediaFileId, scope: scope(), at: Date.now(), clockOffsetMs: clockOffsetMs(), final: options?.final ?? false};
      const key = keyOf(entry.scope, mediaFileId);
      const slot = slotFor(key);
      if (slot.next) supersede(slot, slot.next, entry);
      slot.next = entry;
      store(key, entry);
      const saved = new Promise<void>((resolve) => slot.waiters.push({at: entry, resolve}));
      // The other titles too: one may have been waiting for its profile to come back.
      flush();
      return saved;
    },
    pending(mediaFileId) {
      const slot = slots.get(keyOf(scope(), mediaFileId));
      const entry = slot?.next ?? slot?.sending;
      return entry ? {...entry, occurredAtMs: entry.at + (entry.clockOffsetMs ?? clockOffsetMs() ?? 0)} : null;
    },
    flush,
  };
}

const writers = new WeakMap<object, ProgressWriter>();

/** The one writer of this API client, so a remounted player joins the saves still in flight instead of racing them. */
export function progressWriterFor(client: ApiClient): ProgressWriter {
  let writer = writers.get(client);
  if (!writer) {
    writer = createProgressWriter({
      send: (scope, mediaFileId, update) => clientForProfile(client, scope).updateWatchProgress(mediaFileId, update),
      clockOffsetMs: () => serverClockOffsetMs(client.resolveUrl('')),
    });
    writers.set(client, writer);
  }
  return writer;
}
