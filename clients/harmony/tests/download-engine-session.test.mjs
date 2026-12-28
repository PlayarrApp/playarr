// DownloadEngine must drop stale 401 retries and clear its queue when the session changes.
import assert from "node:assert/strict";
import test from "node:test";
import { loadEts, settle } from "./ets-loader.mjs";

const LIMIT = { timeout: 2000 };
globalThis.AppStorage = { get: () => undefined };

let sent = [];
let appended = [];
let deleted = [];
let savedIndexes = [];
let sessionChangeCb = null;
let sessionToken = "access-a";
let sessionGeneration = 1;
let refreshCalls = 0;
let refreshHandler = async () => {
  refreshCalls += 1;
  sessionToken = "access-a2";
  return true;
};

const ticketReady = {
  id: "ticket-1",
  status: "ready",
  size_bytes: 16,
  container: "mp4",
  expires_at: "2099-01-01T00:00:00Z",
  error_message: null,
};

const stubs = {
  getPlayarrClient: () => ({
    postJson: async () => ({ kind: "ok", status: 201, value: ticketReady }),
    getJson: async () => ({ kind: "ok", status: 200, value: ticketReady }),
    deleteJson: async () => ({ kind: "ok", status: 204, value: {} }),
  }),
  getServerDirectory: () => ({
    getActiveBaseUrl: () => "https://playarr.example.com",
  }),
  getSessionManager: () => ({
    getAccessToken: () => sessionToken,
    getSessionGeneration: () => sessionGeneration,
    refreshAccessToken: () => refreshHandler(),
  }),
  onSessionChange: (cb) => {
    sessionChangeCb = cb;
  },
  sendHttpRequest: (url, options) =>
    new Promise((resolve) => {
      sent.push({ url, bearer: options.headers.get("Authorization"), reply: resolve });
    }),
  initDownloadStore: () => undefined,
  loadIndex: () => [],
  saveIndex: (records) => {
    savedIndexes.push(records.map((r) => ({ id: r.id, status: r.status, downloadedBytes: r.downloadedBytes })));
    return true;
  },
  downloadPath: (fileName) => `/files/downloads/${fileName}`,
  appendBytes: (filePath, data) => {
    appended.push({ filePath, size: data.byteLength });
    return true;
  },
  fileSize: () => 0,
  deleteFile: (filePath) => {
    deleted.push(filePath);
  },
  logWarn: () => undefined,
};

const { downloadEngine } = await loadEts("download/DownloadEngine.ets", { stubs });
downloadEngine.start({});

function resetState() {
  if (sessionChangeCb !== null) {
    sessionChangeCb();
  }
  sent = [];
  appended = [];
  deleted = [];
  savedIndexes = [];
  sessionToken = "access-a";
  sessionGeneration = 1;
  refreshCalls = 0;
  refreshHandler = async () => {
    refreshCalls += 1;
    sessionToken = "access-a2";
    return true;
  };
}

function switchSession(nextToken) {
  sessionGeneration += 1;
  sessionToken = nextToken;
  sessionChangeCb();
}

test("a 401 on a download chunk within one session refreshes and retries once", LIMIT, async () => {
  resetState();
  downloadEngine.enqueue("mf-1", "w-1", "Test Movie A", "movie", "original", "forever");
  await settle();
  assert.equal(sent.length, 1);
  assert.equal(sent[0].bearer, "Bearer access-a");
  sent[0].reply({ status: 401 });
  await settle();
  assert.equal(refreshCalls, 1);
  assert.equal(sent.length, 2);
  assert.equal(sent[1].bearer, "Bearer access-a2");
  sent[1].reply({ status: 206, bodyBytes: new ArrayBuffer(16) });
  await settle();
  assert.equal(appended.length, 1);
  assert.equal(appended[0].size, 16);
  assert.equal(downloadEngine.list()[0].status, "ready");
});

test("a late 401 on a download chunk after a profile switch neither refreshes nor retries", LIMIT, async () => {
  resetState();
  downloadEngine.enqueue("mf-1", "w-1", "Test Movie A", "movie", "original", "forever");
  await settle();
  assert.equal(sent.length, 1);
  switchSession("access-b");
  assert.equal(downloadEngine.list().length, 0);
  assert.deepEqual(deleted, ["/files/downloads/ticket-1.mp4"]);
  sent[0].reply({ status: 401 });
  await settle();
  assert.equal(refreshCalls, 0);
  assert.equal(sent.length, 1);
  assert.equal(appended.length, 0);
  assert.equal(downloadEngine.list().length, 0);
});

test("a new download enqueued after a profile switch runs while an old chunk is still in flight", LIMIT, async () => {
  resetState();
  downloadEngine.enqueue("mf-1", "w-1", "Test Movie A", "movie", "original", "forever");
  await settle();
  assert.equal(sent.length, 1);
  switchSession("access-b");
  downloadEngine.enqueue("mf-2", "w-2", "Test Movie B", "movie", "original", "forever");
  await settle();
  assert.equal(sent.length, 2);
  assert.equal(sent[1].bearer, "Bearer access-b");
  sent[0].reply({ status: 206, bodyBytes: new ArrayBuffer(16) });
  await settle();
  assert.equal(appended.length, 0);
  sent[1].reply({ status: 206, bodyBytes: new ArrayBuffer(16) });
  await settle();
  assert.equal(appended.length, 1);
  assert.equal(downloadEngine.list().length, 1);
  assert.equal(downloadEngine.list()[0].mediaFileId, "mf-2");
  assert.equal(downloadEngine.list()[0].status, "ready");
});
