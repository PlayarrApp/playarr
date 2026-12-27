#!/usr/bin/env node
// Starts the static parity server on loopback inside one CI job (Linux, macOS or Windows) and leaves it running for the later steps.
// static-server.sh is the workstation version: it needs systemd and a LAN address. This one needs only Node and a built server.
// Usage: serve-ci.mjs --data <dir of build-db.mjs --home> --server-bin <playarr-server> --work <new dir>
// The capture steps read what it appends to $GITHUB_ENV: PARITY_SERVER_URL, PARITY_USERNAME, PARITY_PASSWORD (the public fixture
// password: the server is loopback-only, holds generated content and dies with the job) and PARITY_DIRECT_PLAY_FILE_ID.
import { spawn } from "node:child_process";
import { randomBytes } from "node:crypto";
import { appendFileSync, copyFileSync, existsSync, mkdirSync, openSync, readFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath } from "node:url";
import { FIXTURE_PASSWORD } from "../../fixtures/catalog.mjs";
import { parseEnvFile } from "../parity-config.mjs";
import { CLIP, MOVIES } from "./catalogue.mjs";

const here = fileURLToPath(new URL(".", import.meta.url));
const arg = (n) => { const i = process.argv.indexOf(`--${n}`); return i >= 0 ? process.argv[i + 1] : undefined; };
if (!arg("data") || !arg("server-bin") || !arg("work")) throw new Error("usage: serve-ci.mjs --data <dir> --server-bin <playarr-server> --work <dir>");
const data = resolve(arg("data")), bin = resolve(arg("server-bin")), work = resolve(arg("work"));
const cfg = { ...parseEnvFile(readFileSync(join(here, "../parity.env"), "utf8")) };
for (const k of Object.keys(cfg)) if (process.env[k]) cfg[k] = process.env[k];
const url = `http://127.0.0.1:${cfg.PARITY_SERVER_PORT}`, clip = join(data, "media", CLIP.file);
for (const f of [bin, clip, join(data, "pristine.db")]) if (!existsSync(f)) throw new Error(`missing ${f}`);

mkdirSync(work, { recursive: true });
const db = join(work, "playarr.db"), log = join(work, "server.log");
copyFileSync(join(data, "pristine.db"), db);
// The library was built on another machine: every file row points at the one clip, wherever this job unpacked it.
const sql = new DatabaseSync(db);
sql.prepare("update media_files set path = ?").run(clip);
sql.close();

// Only what a process needs from the host: no PLAYARR_*, proxy or token variable of the job reaches the server.
const host = Object.fromEntries(["PATH", "HOME", "USERPROFILE", "SystemRoot", "SystemDrive", "TEMP", "TMP", "TMPDIR", "LOCALAPPDATA", "APPDATA"].filter((k) => process.env[k]).map((k) => [k, process.env[k]]));
const out = openSync(log, "a");
const start = (command, args, env) => { const child = spawn(command, args, { detached: true, windowsHide: true, stdio: ["ignore", out, out], env }); child.on("error", (e) => { throw e; }); child.unref(); return child; };
const art = start(process.execPath, [join(here, "art-server.mjs"), join(data, "art"), cfg.PARITY_ART_PORT], host);
const server = start(bin, [], {
  ...host,
  // No "//": the server parses this as a URL, which would read a Windows drive ("D:") as a host and drop its colon.
  DATABASE_URL: `sqlite:${db.replaceAll("\\", "/")}?mode=rwc`,
  PLAYARR_HTTP_BIND_ADDR: `127.0.0.1:${cfg.PARITY_SERVER_PORT}`,
  PLAYARR_METRICS_BIND_ADDR: `127.0.0.1:${Number(cfg.PARITY_BUILD_PORT) + 1}`,
  PLAYARR_JWT_SECRET: randomBytes(32).toString("hex"),
  PLAYARR_AUTH_MODE: "full-account", PLAYARR_STATIC: "1", PLAYARR_LANGUAGE_INDEXER: "off",
  PLAYARR_ARTWORK_CACHE_DIR: join(work, "artwork"), PLAYARR_LOG: process.env.PLAYARR_LOG ?? "info",
});

// Ready means a capture can use it: the account signs in, the pinned film resolves to its playable file and artwork is served.
const film = JSON.parse(readFileSync(join(here, "../suite.json"), "utf8")).screens.find((s) => s.id === "film-detail").open.split("/").at(-1);
const pinned = MOVIES.find((m) => m.workId === film);
if (!pinned) throw new Error("the suite's film-detail title is not in the static catalogue");
const json = async (path, init) => { const r = await fetch(url + path, { ...init, signal: AbortSignal.timeout(10000) }); if (!r.ok) throw new Error(`${path}: HTTP ${r.status}`); return r.json(); };
async function probe() {
  const login = await json("/api/v1/auth/login", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ username: cfg.PARITY_ACCOUNT_NAME, password: FIXTURE_PASSWORD,
    device_id: "00000000-0000-4000-8000-0000000000c1", device_name: "parity-ci-probe", client_platform: "web", client_version: "parity" }) });
  const work = await json(`/api/v1/catalog/${film}`, { headers: { authorization: `Bearer ${login.access_token}` } });
  if (work.media_file_id !== pinned.fileId) throw new Error("the pinned film has another media file");
  const poster = await fetch(`http://127.0.0.1:${cfg.PARITY_ART_PORT}/art/${film}-poster.png`, { signal: AbortSignal.timeout(10000) });
  if (!poster.ok) throw new Error(`artwork: HTTP ${poster.status}`);
}
let failure = new Error("not probed");
for (const deadline = Date.now() + 90_000; failure && Date.now() < deadline;) {
  if ([server, art].some((c) => c.exitCode !== null || c.signalCode !== null)) break;
  failure = await probe().then(() => null, (e) => e);
  if (failure) await new Promise((r) => setTimeout(r, 500));
}
if (failure) {
  console.error(readFileSync(log, "utf8").split("\n").slice(-60).join("\n"));
  console.error(`static parity server did not become ready: ${failure.message} (server exit ${server.exitCode ?? server.signalCode}, artwork exit ${art.exitCode ?? art.signalCode})`);
  for (const child of [server, art]) try { child.kill(); } catch { /* already gone */ }
  process.exit(1);
}
if (process.env.GITHUB_ENV)
  appendFileSync(process.env.GITHUB_ENV, Object.entries({ PARITY_SERVER_URL: url, PARITY_USERNAME: cfg.PARITY_ACCOUNT_NAME, PARITY_PASSWORD: FIXTURE_PASSWORD, PARITY_DIRECT_PLAY_FILE_ID: pinned.fileId, PARITY_SERVER_LOG: log })
    .map(([k, v]) => `${k}=${v}\n`).join(""));
console.log(`static parity server ready on ${url} (server pid ${server.pid}, artwork pid ${art.pid})`);
process.exit(0);
