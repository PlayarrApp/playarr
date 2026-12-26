import assert from "node:assert/strict";
import test from "node:test";
import { loadEts, settle } from "./ets-loader.mjs";

const sent = [];
let network = Promise.resolve();
const { PlaybackSessionReporter } = await loadEts("player/PlaybackSessionReporter.ets", {
  stubs: {
    sendPlaybackSessionEvent: async (_id, event) => {
      sent.push(event.kind);
      await network;
      return { kind: "ok" };
    },
    putWatchProgress: async () => {
      sent.push("progress");
      return { kind: "ok" };
    },
  },
});

async function started() {
  network = Promise.resolve();
  const reporter = new PlaybackSessionReporter("session", 0, "file-a", 60000);
  reporter.reportStart();
  await settle();
  sent.length = 0;
  return reporter;
}

test("teardown sends the last heartbeat, the stop and the progress", async () => {
  const reporter = await started();
  await reporter.teardown({ kind: "stop", reason: "user_stopped" }, 42000);
  assert.deepEqual(sent, ["heartbeat", "stop", "progress"]);
});

test("an abandoned teardown sends nothing after the request already in flight", async () => {
  const reporter = await started();
  let release = () => {};
  network = new Promise((resolve) => {
    release = resolve;
  });
  const closing = reporter.teardown({ kind: "stop", reason: "user_stopped" }, 42000);
  await settle();
  reporter.abandon();
  release();
  await closing;
  await reporter.flushProgress(43000);
  assert.deepEqual(sent, ["heartbeat"]);
});
