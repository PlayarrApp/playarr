// A token refresh or request that is still in flight when the session changes must not touch the next session.
import assert from "node:assert/strict";
import test from "node:test";
import { loadEts, settle } from "./ets-loader.mjs";

const store = { access: null, refresh: null };
// A request nobody answers fails its test instead of holding the run.
const LIMIT = { timeout: 2000 };
let sent = [];
let beforeWrite = async () => undefined;

const stubs = {
  getAccessToken: async () => store.access,
  getRefreshToken: async () => store.refresh,
  saveAccessToken: async (token) => {
    await beforeWrite("access", token);
    store.access = token;
  },
  saveRefreshToken: async (token) => {
    await beforeWrite("refresh", token);
    store.refresh = token;
  },
  clearAllSecrets: async () => {
    store.access = null;
    store.refresh = null;
  },
  getDeviceId: async () => "device-1",
  // Every request stays open until the test answers it.
  sendHttpRequest: (url, options) =>
    new Promise((resolve) => {
      sent.push({ url, body: options.body, bearer: options.headers.get("Authorization"), reply: resolve });
    }),
};
const { SessionManager } = await loadEts("auth/SessionManager.ets", { stubs });
const { PlayarrClient } = await loadEts("net/PlayarrClient.ets", { stubs });

const directory = {
  getActiveBaseUrl: () => "https://playarr.example.com",
  getFailoverCandidates: () => [{ url: "https://peer.example.com" }],
  setPeerAddressBundle: () => undefined,
};

async function sessionA() {
  sent = [];
  beforeWrite = async () => undefined;
  const session = new SessionManager(directory, "test");
  await session.establishSession("access-a", "refresh-a", 900);
  return session;
}

function rotated(name) {
  const body = { access_token: `access-${name}`, refresh_token: `refresh-${name}`, expires_in: 900, peer_addresses: null };
  return { status: 200, contentType: "application/json", bodyText: JSON.stringify(body) };
}

const unauthorised = { status: 401, contentType: "application/json", bodyText: '{"error":"unauthorized"}' };

function assertSession(session, name) {
  const access = name === null ? null : `access-${name}`;
  const refresh = name === null ? null : `refresh-${name}`;
  assert.equal(session.getAccessToken(), access);
  assert.deepEqual(store, { access, refresh });
}

test("a refresh within one session still rotates the tokens", LIMIT, async () => {
  const session = await sessionA();
  const refresh = session.refreshAccessToken();
  await settle();
  sent[0].reply(rotated("a2"));
  assert.equal(await refresh, true);
  assertSession(session, "a2");
});

test("a refresh that finishes after sign-out does not bring the session back", LIMIT, async () => {
  const session = await sessionA();
  const refresh = session.refreshAccessToken();
  await settle();
  await session.signOut();
  sent[0].reply(rotated("a2"));
  assert.equal(await refresh, false);
  assertSession(session, null);
});

test("a refresh that finishes after a profile switch does not replace the new tokens", LIMIT, async () => {
  const session = await sessionA();
  const refresh = session.refreshAccessToken();
  await settle();
  await session.establishSession("access-b", "refresh-b", 900);
  sent[0].reply(rotated("a2"));
  assert.equal(await refresh, false);
  assertSession(session, "b");
});

test("a refresh rejected after a profile switch does not clear the new session", LIMIT, async () => {
  const session = await sessionA();
  const refresh = session.refreshAccessToken();
  await settle();
  await session.establishSession("access-b", "refresh-b", 900);
  sent[0].reply(unauthorised);
  assert.equal(await refresh, false);
  assertSession(session, "b");
  assert.equal(session.needsRePairing(), false);
});

test("a refresh that loses its server after a profile switch does not try the old token elsewhere", LIMIT, async () => {
  const session = await sessionA();
  const refresh = session.refreshAccessToken();
  await settle();
  await session.establishSession("access-b", "refresh-b", 900);
  sent[0].reply({ status: 0 });
  assert.equal(await refresh, false);
  assert.equal(sent.length, 1);
});

test("a session change that starts while a refresh is being stored wins", LIMIT, async () => {
  for (const next of [null, "b"]) {
    const session = await sessionA();
    let release;
    beforeWrite = (kind, token) =>
      kind === "access" && token === "access-a2" ? new Promise((resolve) => { release = resolve; }) : Promise.resolve();
    const refresh = session.refreshAccessToken();
    await settle();
    sent[0].reply(rotated("a2"));
    await settle();
    const change = next === null ? session.signOut() : session.establishSession("access-b", "refresh-b", 900);
    await settle();
    release();
    await Promise.all([refresh, change]);
    assertSession(session, next);
  }
});

test("a refresh that starts while the next session is being stored does not spend its refresh token", LIMIT, async () => {
  const session = await sessionA();
  let release;
  beforeWrite = (kind) => (kind === "refresh" ? new Promise((resolve) => { release = resolve; }) : Promise.resolve());
  const change = session.establishSession("access-b", "refresh-b", 900);
  await settle();
  const refresh = session.refreshAccessToken();
  await settle();
  release();
  await change;
  assert.equal(await refresh, false);
  assert.equal(sent.length, 0);
  assertSession(session, "b");
});

test("the new session runs its own refresh while the old one is still in flight", LIMIT, async () => {
  const session = await sessionA();
  const oldRefresh = session.refreshAccessToken();
  await settle();
  await session.establishSession("access-b", "refresh-b", 900);
  const newRefresh = session.refreshAccessToken();
  await settle();
  assert.equal(JSON.parse(sent[1].body).refresh_token, "refresh-b");
  sent[0].reply(rotated("a2"));
  assert.equal(await oldRefresh, false);
  // The old refresh must not release the new one's single-flight slot.
  const joined = session.refreshAccessToken();
  await settle();
  assert.equal(sent.length, 2);
  sent[1].reply(rotated("b2"));
  assert.deepEqual(await Promise.all([newRefresh, joined]), [true, true]);
  assertSession(session, "b2");
});

test("a PIN unlock that finishes after sign-out does not bring the session back", LIMIT, async () => {
  const session = await sessionA();
  const unlock = session.unlockWithPin("0000");
  await settle();
  await session.signOut();
  sent[0].reply(rotated("a2"));
  assert.equal(await unlock, "unauthorized");
  assertSession(session, null);
});

test("a 401 within one session is refreshed and replayed once", LIMIT, async () => {
  const session = await sessionA();
  const save = new PlayarrClient(directory, session, "test").postJson("/api/v1/progress", { position: 10 });
  await settle();
  sent[0].reply(unauthorised);
  await settle();
  sent[1].reply(rotated("a2"));
  await settle();
  assert.equal(sent[2].bearer, "Bearer access-a2");
  sent[2].reply({ status: 204 });
  assert.equal((await save).kind, "ok");
});

test("a 401 that arrives after a profile switch is neither refreshed nor replayed as the new profile", LIMIT, async () => {
  const session = await sessionA();
  const save = new PlayarrClient(directory, session, "test").postJson("/api/v1/progress", { position: 10 });
  await settle();
  await session.establishSession("access-b", "refresh-b", 900);
  sent[0].reply(unauthorised);
  const result = await save;
  assert.equal(result.kind, "http_failure");
  assert.equal(result.status, 401);
  assert.deepEqual(sent.map((request) => request.bearer), ["Bearer access-a"]);
  assertSession(session, "b");
});

test("a 401 whose refresh is overtaken by a profile switch is not replayed as the new profile", LIMIT, async () => {
  const session = await sessionA();
  const save = new PlayarrClient(directory, session, "test").postJson("/api/v1/progress", { position: 10 });
  await settle();
  sent[0].reply(unauthorised);
  await settle();
  await session.establishSession("access-b", "refresh-b", 900);
  sent[1].reply(rotated("a2"));
  assert.equal((await save).kind, "http_failure");
  assert.equal(sent.length, 2);
  assertSession(session, "b");
});

test("a refresh arriving while a PIN unlock is in flight joins it instead of spending the old token twice", LIMIT, async () => {
  const session = await sessionA();
  const unlock = session.unlockWithPin("1234");
  await settle();
  const refresh = session.refreshAccessToken();
  await settle();
  assert.equal(sent.length, 1);
  assert.ok(sent[0].url.endsWith("/api/v1/auth/unlock"));
  sent[0].reply(rotated("a2"));
  assert.equal(await unlock, "ok");
  assert.equal(await refresh, true);
  assertSession(session, "a2");
});

test("a PIN unlock arriving while a refresh is in flight waits for it and skips unlock on success", LIMIT, async () => {
  const session = await sessionA();
  const refresh = session.refreshAccessToken();
  await settle();
  const unlock = session.unlockWithPin("1234");
  await settle();
  assert.equal(sent.length, 1);
  assert.ok(sent[0].url.endsWith("/api/v1/auth/refresh"));
  sent[0].reply(rotated("a2"));
  assert.equal(await refresh, true);
  assert.equal(await unlock, "ok");
  assert.equal(sent.length, 1);
  assertSession(session, "a2");
});

test("a PIN unlock arriving while a refresh is in flight runs after a failed refresh", LIMIT, async () => {
  const session = await sessionA();
  const refresh = session.refreshAccessToken();
  await settle();
  const unlock = session.unlockWithPin("1234");
  await settle();
  assert.equal(sent.length, 1);
  sent[0].reply({ status: 403, contentType: "application/json", bodyText: '{"error":"pin_required"}' });
  await settle();
  assert.equal(await refresh, false);
  assert.equal(sent.length, 2);
  assert.ok(sent[1].url.endsWith("/api/v1/auth/unlock"));
  sent[1].reply(rotated("a2"));
  assert.equal(await unlock, "ok");
  assertSession(session, "a2");
});

test("establishSession rolls back the first token write when the second write fails", LIMIT, async () => {
  const session = await sessionA();
  beforeWrite = async (kind, token) => {
    if (kind === "access" && token === "access-b") {
      throw new Error("keystore full");
    }
  };
  await assert.rejects(() => session.establishSession("access-b", "refresh-b", 900), /keystore full/);
  assertSession(session, "a");
});
