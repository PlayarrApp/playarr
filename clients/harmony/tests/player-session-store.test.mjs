import assert from "node:assert/strict";
import test from "node:test";
import { loadEts, settle } from "./ets-loader.mjs";

const storage = new Map();
// The store's timers must not keep a failing run alive.
const startInterval = globalThis.setInterval;
globalThis.setInterval = (callback, ms) => startInterval(callback, ms).unref();
globalThis.AppStorage = { setOrCreate: (key, value) => storage.set(key, value) };

const { playerSessionStore: store, MINI_PLAYER_VISIBLE_KEY } = await loadEts("player/PlayerSessionStore.ets", {
  stubs: { fetchWorkArtworkByPriority: async () => ({ kind: "network_failure" }) },
});

function makeSession(mediaFileId, overrides = {}) {
  const log = [];
  let releaseNetwork = () => {};
  const network = new Promise((resolve) => {
    releaseNetwork = resolve;
  });
  const controller = {
    callbacks: null,
    position: 42000,
    setSurfaceTeardownSuppressed() {},
    setCallbacks(callbacks) {
      this.callbacks = callbacks;
    },
    getCurrentPositionMs() {
      return this.position;
    },
    async teardown() {
      log.push("release");
      this.position = 0;
    },
  };
  const reporter = {
    reportStart: () => log.push("start"),
    reportResume: (ms) => log.push(`resume@${ms}`),
    reportPause: (ms) => log.push(`pause@${ms}`),
    reportHeartbeat() {},
    abandon: () => log.push("abandon"),
    async teardown(outcome, ms) {
      log.push(`${outcome.kind}@${ms}`);
      await network;
    },
  };
  const session = {
    controller, reporter, mediaFileId, workId: `work-${mediaFileId}`, title: "Test Movie A", localPath: "",
    positionMs: 0, durationMs: 60000, isPlaying: false, phase: "ready", hasStartedOnce: false, upNext: [], history: [],
    ...overrides,
  };
  return { session, controller, log, releaseNetwork };
}

test("a new player for the same file stops the minimised one", async () => {
  const a = makeSession("file-a");
  store.enterMinimised(a.session);
  assert.equal(storage.get(MINI_PLAYER_VISIBLE_KEY), true);
  store.beginFullscreen("file-a", "work-file-a", "", "");
  await settle();
  assert.deepEqual(a.log, ["release", "stop@42000"]);
  assert.equal(store.getActiveController(), null);
  a.releaseNetwork();
  await settle();
});

test("a restore claims the session, so the player is not stopped", async () => {
  const a = makeSession("file-a");
  store.enterMinimised(a.session);
  assert.equal(store.takeSessionForRestore("file-a"), a.session);
  await settle();
  assert.deepEqual(a.log, []);
});

test("closing a second session while the first still waits for the network stops both players", async () => {
  const a = makeSession("file-a");
  const b = makeSession("file-b");
  store.enterMinimised(a.session);
  const closingA = store.stopFromMiniPlayer();
  store.enterMinimised(b.session);
  const closingB = store.stopFromMiniPlayer();
  await settle();
  // the players are released before the network answers
  assert.deepEqual(a.log, ["release", "stop@42000"]);
  assert.deepEqual(b.log, ["release", "stop@42000"]);
  a.releaseNetwork();
  b.releaseNetwork();
  await Promise.all([closingA, closingB]);
});

test("playback that begins while minimised reports start once, then resume", async () => {
  const a = makeSession("file-a");
  store.enterMinimised(a.session);
  a.controller.callbacks.onStateChange("playing");
  a.controller.callbacks.onStateChange("paused");
  a.controller.callbacks.onStateChange("playing");
  assert.deepEqual(a.log, ["start", "pause@42000", "resume@42000"]);
  assert.equal(a.session.hasStartedOnce, true);
  a.releaseNetwork();
  await store.stopFromMiniPlayer();
});

test("a session change stops waiting for an unreachable server and silences the old reporter", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const a = makeSession("file-a");
  store.enterMinimised(a.session);
  let done = false;
  const change = store.stopForSessionChange().then(() => {
    done = true;
  });
  await settle();
  assert.deepEqual(a.log, ["release", "stop@42000"]);
  assert.equal(done, false);
  t.mock.timers.tick(3000);
  await change;
  assert.deepEqual(a.log, ["release", "stop@42000", "abandon"]);
  a.releaseNetwork();
  await settle();
});

test("a session change waits for a reachable server and abandons nothing", async () => {
  const a = makeSession("file-a");
  store.enterMinimised(a.session);
  a.releaseNetwork();
  await store.stopForSessionChange();
  assert.deepEqual(a.log, ["release", "stop@42000"]);
});
