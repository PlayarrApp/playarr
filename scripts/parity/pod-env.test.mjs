// The Android parity scripts run in a container: no systemd user bus, no ~/.secrets, the SDK anywhere ANDROID_HOME says.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";

const here = fileURLToPath(new URL(".", import.meta.url));
const scratch = process.env.PLAYARR_PARITY_TEST_OUT;
if (!scratch) throw new Error("set PLAYARR_PARITY_TEST_OUT to a task-scoped scratch directory");
const tmp = () => { mkdirSync(scratch, { recursive: true }); return mkdtempSync(join(scratch, "pod-env-")); };
const exe = (dir, name, body) => { mkdirSync(dir, { recursive: true }); const f = join(dir, name); writeFileSync(f, `#!/bin/sh\n${body}\n`); chmodSync(f, 0o755); return f; };
const bash = (script, env) => spawnSync("bash", ["-euo", "pipefail", "-c", script], { encoding: "utf8", env });

test("android-env.sh prefers ANDROID_HOME and exports its adb", () => {
  const root = tmp(), sdk = join(root, "sdk");
  const adb = exe(join(sdk, "platform-tools"), "adb", "exit 0");
  const r = bash(`. ${here}android-env.sh; command -v adb; echo "$ANDROID_HOME"`, { PATH: process.env.PATH, HOME: root, ANDROID_HOME: sdk });
  assert.equal(r.status, 0, r.stderr);
  assert.deepEqual(r.stdout.trim().split("\n"), [adb, sdk]);
});

test("the static password is read from the environment when ~/.secrets is missing", () => {
  const home = tmp(), env = { PATH: process.env.PATH, HOME: home, PARITY_SERVER_HOST: "127.0.0.1" };
  const ok = spawnSync("node", [join(here, "static-password.mjs")], { encoding: "utf8", env: { ...env, PLAYARR_PARITY_STATIC_PASSWORD: "example-only" } });
  assert.equal(ok.status, 0, ok.stderr);
  assert.equal(ok.stdout, "example-only");
  assert.equal(spawnSync("node", [join(here, "static-password.mjs")], { encoding: "utf8", env }).status, 2);
});

test("the static password prefers the environment over ~/.secrets and falls back when env is empty", () => {
  const home = tmp(), env = { PATH: process.env.PATH, HOME: home, PARITY_SERVER_HOST: "127.0.0.1" };
  writeFileSync(join(home, ".secrets"), "PLAYARR_PARITY_STATIC_PASSWORD=from-file\n", { mode: 0o600 });
  const fromEnv = spawnSync("node", [join(here, "static-password.mjs")], { encoding: "utf8", env: { ...env, PLAYARR_PARITY_STATIC_PASSWORD: "from-env" } });
  assert.equal(fromEnv.status, 0, fromEnv.stderr);
  assert.equal(fromEnv.stdout, "from-env");
  const fromFile = spawnSync("node", [join(here, "static-password.mjs")], { encoding: "utf8", env: { ...env, PLAYARR_PARITY_STATIC_PASSWORD: "" } });
  assert.equal(fromFile.status, 0, fromFile.stderr);
  assert.equal(fromFile.stdout, "from-file");
});

test("the static password strips a leading export prefix from ~/.secrets", () => {
  const home = tmp(), env = { PATH: process.env.PATH, HOME: home, PARITY_SERVER_HOST: "127.0.0.1" };
  writeFileSync(join(home, ".secrets"), "# export PLAYARR_PARITY_STATIC_PASSWORD=ignored\nexport PLAYARR_PARITY_STATIC_PASSWORD=\"exported-pass\"\n", { mode: 0o600 });
  const ok = spawnSync("node", [join(here, "static-password.mjs")], { encoding: "utf8", env });
  assert.equal(ok.status, 0, ok.stderr);
  assert.equal(ok.stdout, "exported-pass");
});

test("no Android script hardcodes the SDK path or the artwork port", () => {
  const files = readdirSync(join(here, "android-mobile"), { recursive: true }).map((f) => join("android-mobile", f))
    .concat(readdirSync(join(here, "android-tv")).map((f) => join("android-tv", f))).filter((f) => /\.(sh|py)$/.test(f));
  assert.ok(files.length > 10);
  for (const f of files) {
    const text = readFileSync(join(here, f), "utf8");
    assert.doesNotMatch(text, /(~|\$HOME)\/Android\/Sdk/, f);
    assert.doesNotMatch(text, /tcp:18495/, f);
  }
});
