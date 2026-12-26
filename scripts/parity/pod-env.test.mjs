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

test("memory-scope.sh runs the command directly when there is no systemd user manager", () => {
  const bin = join(tmp(), "bin");
  exe(bin, "systemd-run", "exit 1");
  const r = bash(`. ${here}memory-scope.sh; scoped printf '%s|' a 'b c'; ( exec "\${SCOPE[@]}" echo direct )`, { PATH: `${bin}:${process.env.PATH}` });
  assert.equal(r.status, 0, r.stderr);
  assert.equal(r.stdout, "a|b c|direct\n");
});

test("memory-scope.sh keeps the memory limits when systemd is available", () => {
  const bin = join(tmp(), "bin");
  exe(bin, "systemd-run", 'echo "$*"');
  const r = bash(`. ${here}memory-scope.sh; scoped job`, { PATH: `${bin}:${process.env.PATH}` });
  assert.match(r.stdout, /MemoryMax=12G .* -- job\n$/);
});

test("the static password is read from the environment when ~/.secrets is missing", () => {
  const home = tmp(), env = { PATH: process.env.PATH, HOME: home, PARITY_SERVER_HOST: "127.0.0.1" };
  const ok = spawnSync("node", [join(here, "static-password.mjs")], { encoding: "utf8", env: { ...env, PLAYARR_PARITY_STATIC_PASSWORD: "example-only" } });
  assert.equal(ok.status, 0, ok.stderr);
  assert.equal(ok.stdout, "example-only");
  assert.equal(spawnSync("node", [join(here, "static-password.mjs")], { encoding: "utf8", env }).status, 2);
});

test("no Android script hardcodes the SDK path or the artwork port", () => {
  const files = readdirSync(join(here, "android-mobile"), { recursive: true }).map((f) => join("android-mobile", f))
    .concat(readdirSync(join(here, "android-tv")).map((f) => join("android-tv", f))).filter((f) => /\.(sh|py)$/.test(f));
  assert.ok(files.length > 10);
  for (const f of files) {
    const text = readFileSync(join(here, f), "utf8");
    assert.doesNotMatch(text, /(~|\$HOME)\/Android\/Sdk\/platform-tools/, f);
    assert.doesNotMatch(text, /tcp:18495/, f);
  }
});
