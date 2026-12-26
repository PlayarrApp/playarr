// capture-ios.sh against a fake `xcrun`: every launch names the account the app must confirm, and a capture without that confirmation fails.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const script = fileURLToPath(new URL("./capture-ios.sh", import.meta.url));

function capture(state) {
  const dir = mkdtempSync(join(tmpdir(), "capture-ios-"));
  mkdirSync(join(dir, "data/Documents"), { recursive: true });
  // A state left by an earlier launch must never count for this one.
  writeFileSync(join(dir, "data/Documents/parity-state.json"), JSON.stringify({ identityVerified: true }));
  writeFileSync(join(dir, "xcrun"), `#!/usr/bin/env bash
case "$2" in
  get_app_container) echo "$FAKE/data";;
  launch) echo "$SIMCTL_CHILD_PLAYARR_PARITY_EXPECTED_USERNAME" >> "$FAKE/launches"; [[ -z "$STATE" ]] || echo "$STATE" > "$FAKE/data/Documents/parity-state.json";;
  io) echo png > "\${@: -1}";;
esac
`);
  chmodSync(join(dir, "xcrun"), 0o755);
  writeFileSync(join(dir, "screens.json"), JSON.stringify({ user: "viewer", screens: [{ id: "home", native: "home", settle: "0" }, { id: "blocked", native: "home", nativeUser: "child", settle: "0" }] }));
  const run = spawnSync("bash", [script, "udid", "bundle", join(dir, "screens.json"), "http://127.0.0.1:1", "secret", join(dir, "out")],
    { encoding: "utf8", env: { ...process.env, PATH: `${dir}:${process.env.PATH}`, FAKE: dir, STATE: state ? JSON.stringify(state) : "", PARITY_IDENTITY_SECONDS: "0.5" } });
  const result = { status: run.status, output: run.stdout + run.stderr, captured: ["home", "blocked"].filter((id) => existsSync(join(dir, "out", `${id}.png`))), launches: readFileSync(join(dir, "launches"), "utf8").trim().split("\n") };
  rmSync(dir, { recursive: true, force: true });
  return result;
}

test("each launch names its own account and is captured once the app confirms it", () => {
  const r = capture({ identityVerified: true });
  assert.equal(r.status, 0, r.output);
  assert.deepEqual(r.launches, ["viewer", "child"]);
  assert.deepEqual(r.captured, ["home", "blocked"]);
});

test("a failed sign-in check stops the capture with the app's reason", () => {
  const r = capture({ identityVerified: false, failure: "identity-mismatch" });
  assert.notEqual(r.status, 0);
  assert.match(r.output, /identity-mismatch/);
  assert.deepEqual(r.captured, []);
});

test("a sign-in that is never confirmed fails, whatever an earlier launch reported", () => {
  const r = capture(null);
  assert.notEqual(r.status, 0);
  assert.match(r.output, /did not verify/);
  assert.deepEqual(r.captured, []);
});
