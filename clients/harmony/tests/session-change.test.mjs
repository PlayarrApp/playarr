import assert from "node:assert/strict";
import test from "node:test";
import { loadEts } from "./ets-loader.mjs";

const log = [];
const { SessionManager } = await loadEts("auth/SessionManager.ets", {
  stubs: {
    clearAllSecrets: async () => log.push("clear"),
    saveAccessToken: async () => log.push("save"),
  },
});

function manager() {
  log.length = 0;
  const session = new SessionManager({}, "test");
  session.setBeforeSessionChange(async () => {
    log.push(`before:${session.getAccessToken()}`);
  });
  session.setSessionChangeListener(() => {
    log.push(`changed:${session.getAccessToken()}`);
  });
  return session;
}

test("the hook runs with the old token before it is replaced or cleared, the listener after", async () => {
  const session = manager();
  await session.establishSession("one", "r1", 900);
  await session.establishSession("two", "r2", 900);
  await session.signOut();
  assert.deepEqual(log, [
    "before:null", "save", "changed:one",
    "before:one", "save", "changed:two",
    "before:two", "clear", "changed:null",
  ]);
});

test("a failing hook never blocks a sign-out", async () => {
  const session = manager();
  await session.establishSession("one", "r1", 900);
  session.setBeforeSessionChange(async () => {
    throw new Error("offline");
  });
  await session.signOut();
  assert.equal(session.getAccessToken(), null);
});
