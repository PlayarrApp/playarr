import test from "node:test";
import assert from "node:assert/strict";

import { liveEventsUrl } from "../main/ets/core/Endpoints";
import {
  LIVE_STATE_CONNECTED,
  LIVE_STATE_UNSUPPORTED,
  LiveEventsCoordinator,
  LiveEventsGate,
  LiveResponseGate,
  SseParser,
  backoffDelayMs,
  buildLiveEventHeaders,
  isEventStreamResponse,
  isTransientLiveStatus,
  mapChangeToInvalidations,
  parseLiveEvent,
} from "../main/ets/core/LiveEvents";
import type {
  LiveInvalidation,
  LiveStreamCallbacks,
  LiveStreamOpenHandle,
  LiveStreamTransport,
} from "../main/ets/core/LiveEvents";

test("liveEventsUrl builds path with optional after cursor", () => {
  assert.equal(liveEventsUrl(), "/api/v1/events");
  assert.equal(liveEventsUrl(0), "/api/v1/events");
  assert.equal(liveEventsUrl(42), "/api/v1/events?after=42");
});

test("SseParser handles split chunks, CRLF/CR/LF, comments, and multi-line data", () => {
  const parser = new SseParser();
  assert.deepEqual(parser.feed(": heartbeat\r\n\r\nid: 7"), []);
  assert.deepEqual(parser.feed("\revent: change\r\ndata: line-1\r"), []);
  const frames = parser.feed("\ndata: line-2\n\n");
  assert.equal(frames.length, 1);
  assert.equal(frames[0].id, "7");
  assert.equal(frames[0].event, "change");
  assert.equal(frames[0].data, "line-1\nline-2");
});

test("parseLiveEvent decodes ready, change, resync and drops unknown/malformed frames", () => {
  const ready = parseLiveEvent({
    id: "12",
    event: "ready",
    data: JSON.stringify({ seq: 10, retention_ms: 600000, heartbeat_ms: 15000 }),
  });
  assert.ok(ready !== null);
  assert.equal(ready.kind, "ready");
  assert.equal(ready.seq, 12);
  assert.equal(ready.retentionMs, 600000);

  const change = parseLiveEvent({
    id: "13",
    event: "change",
    data: JSON.stringify({ seq: 13, type: "watch", entity: "work", id: "work-1", changed: ["progress"], at: 100 }),
  });
  assert.ok(change !== null);
  assert.equal(change.kind, "change");
  assert.equal(change.eventType, "watch");
  assert.equal(change.id, "work-1");

  const resync = parseLiveEvent({
    id: "14",
    event: "resync",
    data: JSON.stringify({ reason: "expired", seq: 14 }),
  });
  assert.ok(resync !== null);
  assert.equal(resync.kind, "resync");
  assert.equal(resync.reason, "expired");

  assert.equal(parseLiveEvent({ id: "15", event: "unknown", data: "{}" }), null);
  assert.equal(parseLiveEvent({ id: "16", event: "change", data: "not-json" }), null);
});

test("mapChangeToInvalidations handles scoped, bulk, and account events", () => {
  const watch = parseLiveEvent({
    id: "1",
    event: "change",
    data: JSON.stringify({ seq: 1, type: "watch", entity: "work", id: "w-1", changed: ["progress"] }),
  });
  assert.ok(watch !== null);
  assert.deepEqual(mapChangeToInvalidations(watch), [{ area: "progress", key: "w-1" }]);

  const bulk = parseLiveEvent({
    id: "2",
    event: "change",
    data: JSON.stringify({ seq: 2, type: "library", entity: "*", changed: ["bulk"] }),
  });
  assert.ok(bulk !== null);
  assert.deepEqual(mapChangeToInvalidations(bulk), [{ area: "catalog", key: null }]);

  const group = parseLiveEvent({
    id: "3",
    event: "change",
    data: JSON.stringify({ seq: 3, type: "account", entity: "server_group", id: "self", changed: ["members"] }),
  });
  assert.ok(group !== null);
  assert.deepEqual(mapChangeToInvalidations(group), [{ area: "serverGroup", key: null }]);
});

test("backoff, status classification, and auth header builder", () => {
  assert.equal(backoffDelayMs(1, 0), 750);
  assert.equal(backoffDelayMs(1, 1), 1000);
  assert.equal(backoffDelayMs(2, 1), 2000);
  assert.equal(backoffDelayMs(10, 1), 30000);

  assert.equal(isEventStreamResponse(200, "text/event-stream; charset=utf-8"), true);
  assert.equal(isEventStreamResponse(200, "text/html"), false);
  assert.equal(isEventStreamResponse(404, "text/event-stream"), false);

  assert.equal(isTransientLiveStatus(401), true);
  assert.equal(isTransientLiveStatus(503), true);
  assert.equal(isTransientLiveStatus(404), false);

  const base = new Map<string, string>();
  base.set("Authorization", "Bearer tok-test");
  const built = buildLiveEventHeaders(base, 99);
  assert.equal(built.get("Authorization"), "Bearer tok-test");
  assert.equal(built.get("Accept"), "text/event-stream");
  assert.equal(built.get("Last-Event-ID"), "99");
});

test("LiveEventsCoordinator dispatches invalidations, tracks cursor, and marks unsupported", () => {
  const opened: (number | null)[] = [];
  const states: string[] = [];
  const invalidations: LiveInvalidation[] = [];
  let timerSeq = 1;
  const timers = new Map<number, () => void>();

  const transport: LiveStreamTransport = {
    open(lastEventId: number | null, callbacks: LiveStreamCallbacks): LiveStreamOpenHandle {
      opened.push(lastEventId);
      if (opened.length === 1) {
        callbacks.onOpen(200, "text/event-stream");
        callbacks.onChunk("id: 5\nevent: ready\ndata: {\"seq\":5,\"retention_ms\":600000}\n\n");
        callbacks.onChunk("id: 6\nevent: change\ndata: {\"seq\":6,\"type\":\"playlist\",\"entity\":\"playlist\",\"id\":\"pl-1\",\"changed\":[\"items\"]}\n\n");
        callbacks.onEnd(true);
      } else {
        callbacks.onOpen(200, "text/html");
      }
      return { cancel(): void {} };
    },
  };

  const coordinator = new LiveEventsCoordinator({
    transport,
    pollIntervalMs: 60000,
    now: (): number => 1000,
    random: (): number => 0,
    scheduleTimer: (fn: () => void): number => {
      const id = timerSeq++;
      timers.set(id, fn);
      return id;
    },
    clearTimer: (id: number): void => {
      timers.delete(id);
    },
    onState: (s: string): void => { states.push(s); },
    onInvalidations: (items: LiveInvalidation[]): void => {
      for (let i = 0; i < items.length; i++) {
        invalidations.push(items[i]);
      }
    },
  });

  coordinator.setActive(true);
  // Fire the queued reconnect timer once.
  const pending = Array.from(timers.entries());
  for (let i = 0; i < pending.length; i++) {
    const id = pending[i][0];
    const fn = pending[i][1];
    if (states.indexOf(LIVE_STATE_UNSUPPORTED) === -1) {
      timers.delete(id);
      fn();
    }
  }

  assert.equal(coordinator.getLastEventId(), 6);
  assert.deepEqual(invalidations, [{ area: "playlists", key: "pl-1" }]);
  assert.equal(states.indexOf(LIVE_STATE_CONNECTED) !== -1, true);
  assert.equal(coordinator.getState(), LIVE_STATE_UNSUPPORTED);
  assert.deepEqual(opened, [null, 6]);
  coordinator.dispose();
});

test("LiveResponseGate reports 200 early only for a real event stream", () => {
  const sse = new LiveResponseGate();
  assert.equal(sse.onHeaders("text/event-stream; charset=utf-8"), true);
  assert.equal(sse.mayEnd(), true);
  assert.equal(sse.onFinalStatus(200), false);

  const refused = new LiveResponseGate();
  assert.equal(refused.onHeaders("application/json"), false);
  assert.equal(refused.mayEnd(), false);
  assert.equal(refused.onFinalStatus(401), true);
  assert.equal(refused.contentType(), "application/json");

  const noHeaders = new LiveResponseGate();
  assert.equal(noHeaders.onFinalStatus(503), true);
  assert.equal(noHeaders.contentType(), null);
});

test("LiveEventsGate needs the foreground and a session, and resets when the session changes", () => {
  const calls: string[] = [];
  const gate = new LiveEventsGate({
    setActive: (active: boolean): void => { calls.push(active ? "on" : "off"); },
    reset: (): void => { calls.push("reset"); },
  });
  const drain = (): string[] => calls.splice(0, calls.length);

  gate.setForeground(true); // signed out
  assert.deepEqual(drain(), ["off"]);
  gate.sessionChanged(true); // pairing finished
  assert.deepEqual(drain(), ["reset", "on"]);
  gate.setForeground(false);
  gate.setForeground(true);
  assert.deepEqual(drain(), ["off", "on"]);
  gate.sessionChanged(false); // sign-out
  assert.deepEqual(drain(), ["off", "reset"]);
  gate.setForeground(false);
  gate.sessionChanged(true); // signed in while in the background
  assert.deepEqual(drain(), ["off", "reset", "off"]);
});
