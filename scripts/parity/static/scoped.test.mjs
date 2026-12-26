// static-server.sh memory guard (scoped.sh): a systemd scope when a user manager answers, the container's own limit when none does, else a refusal.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const script = fileURLToPath(new URL("./scoped.sh", import.meta.url));

function probe(t, { userManager, limits }) {
  const dir = mkdtempSync(join(process.env.PLAYARR_PARITY_TEST_OUT ?? tmpdir(), "scoped-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  mkdirSync(join(dir, "bin")); mkdirSync(join(dir, "cgroup/memory"), { recursive: true });
  writeFileSync(join(dir, "bin/systemd-run"), userManager
    ? '#!/bin/sh\nwhile [ "$1" != "--" ]; do shift; done; shift\nSCOPED=yes exec "$@"\n'
    : '#!/bin/sh\necho "Failed to connect to user scope bus" >&2; exit 1\n', { mode: 0o755 });
  for (const [file, value] of Object.entries(limits)) writeFileSync(join(dir, "cgroup", file), `${value}\n`);
  return spawnSync("bash", ["-euo", "pipefail", "-c", '. "$0"; scoped sh -c \'echo "scoped=${SCOPED:-no} arg=$1"\' _ "a b"', script],
    { encoding: "utf8", env: { PATH: `${join(dir, "bin")}:${process.env.PATH}`, CGROUP_ROOT: join(dir, "cgroup") } });
}

test("uses a systemd user scope when a user manager answers", (t) => {
  const r = probe(t, { userManager: true, limits: { "memory.max": "max" } });
  assert.equal(r.stdout, "scoped=yes arg=a b\n", r.stderr);
});

test("runs directly in a memory-limited container without a user manager", (t) => {
  const r = probe(t, { userManager: false, limits: { "memory.max": "4294967296" } });
  assert.equal(r.stdout, "scoped=no arg=a b\n", r.stderr);
});

for (const [name, limits] of [["cgroup v2", { "memory.max": "max" }], ["cgroup v1", { "memory/memory.limit_in_bytes": "9223372036854771712" }], ["no cgroup files", {}]])
  test(`refuses to run unbounded without a user manager (${name})`, (t) => {
    const r = probe(t, { userManager: false, limits });
    assert.equal(r.status, 1);
    assert.match(r.stderr, /refusing to run unbounded/);
    assert.equal(r.stdout, "");
  });
