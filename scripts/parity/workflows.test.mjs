import assert from "node:assert/strict";
import { mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";
import { test } from "node:test";
import { PNG } from "pngjs";

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(here, "../..");
const workflowsDir = join(repoRoot, ".github/workflows");

function makeSolidPng(w, h, rgba) {
  const png = new PNG({ width: w, height: h });
  for (let i = 0; i < w * h; i += 1) {
    const o = i * 4;
    png.data[o] = rgba[0];
    png.data[o + 1] = rgba[1];
    png.data[o + 2] = rgba[2];
    png.data[o + 3] = rgba[3];
  }
  return PNG.sync.write(png);
}

test("every --only value in parity workflows is accepted by suite-run.mjs", () => {
  const suiteRun = readFileSync(join(here, "suite-run.mjs"), "utf8");
  const match = /const knownOnly = new Set\(\[([^\]]+)\]\)/.exec(suiteRun);
  assert.ok(match, "knownOnly set must exist in suite-run.mjs");
  const knownOnly = new Set([...match[1].matchAll(/"([^"]+)"/g)].map((m) => m[1]));
  const files = readdirSync(workflowsDir).filter((f) => /^parity-.*\.yml$/.test(f)).sort();
  assert.ok(files.length > 0, "expected parity-*.yml workflows");
  for (const file of files) {
    const text = readFileSync(join(workflowsDir, file), "utf8");
    for (const line of text.split("\n")) {
      if (!line.includes("suite-run.mjs")) continue;
      for (const m of line.matchAll(/--only\s+([a-z0-9,_-]+)/g)) {
        for (const section of m[1].split(",")) {
          assert.ok(knownOnly.has(section), `${file} passes unknown --only section "${section}"`);
        }
      }
    }
  }
});

test("Xbox and Harmony parity workflows do not swallow suite-run.mjs failures with || true", () => {
  for (const file of ["parity-xbox.yml", "parity-harmony.yml"]) {
    const text = readFileSync(join(workflowsDir, file), "utf8");
    for (const line of text.split("\n")) {
      if (line.includes("suite-run.mjs")) {
        assert.ok(!/\|\|\s*true\b/.test(line), `${file} must not hide suite-run.mjs failure with || true: ${line.trim()}`);
      }
    }
  }
});

const ALLOWED_SECRET_EXPR_RE = /secrets\.TS_OAUTH_[A-Z0-9_]+|secrets\[format\('PLAYARR_VNC_\{0\}_PASSWORD',\s*matrix\.vnc\)\]/g;

function hasDisallowedSecretReference(text) {
  if (/^\s*secrets\s*:/im.test(text)) return true;
  for (const m of text.matchAll(/\$\{\{([\s\S]*?)\}\}/g)) {
    const stripped = m[1].replace(ALLOWED_SECRET_EXPR_RE, "");
    if (/\bsecrets\b/i.test(stripped)) return true;
  }
  return false;
}

test("every hosted capture job runs its own parity server and needs no outside server or secret", () => {
  for (const [file, platform, scripts] of [["parity-harmony.yml", "windows", ""], ["parity-xbox.yml", "windows", ""], ["parity-apple.yml", "macos", "trusted/"], ["parity-apple-ios.yml", "macos", "trusted/"]]) {
    const text = readFileSync(join(workflowsDir, file), "utf8");
    assert.ok(text.includes(`uses: ./.github/workflows/parity-server.yml\n    with:\n      platform: ${platform}\n`), `${file} builds the server for ${platform}`);
    const start = text.indexOf(`uses: ./${scripts}.github/actions/parity-server\n`);
    assert.ok(start > 0, `${file} starts the server in the capture job`);
    const firstUse = text.indexOf("${{ env.PARITY_SERVER_URL }}");
    assert.ok(firstUse > start, `${file} uses the server only after it started`);
    // Streaming (parity-apple.yml, opt-in) keeps its tailnet and VNC secrets; no server address, account or fixture is one.
    assert.equal(hasDisallowedSecretReference(text), false, `${file} reads a disallowed secret`);
  }
});

test("parity workflow secret guard allows only TS_OAUTH_* and the VNC password lookup", () => {
  const allowed = [
    "${{ secrets.TS_OAUTH_CLIENT_ID }}",
    "${{ secrets.TS_OAUTH_SECRET }}",
    "${{ secrets[format('PLAYARR_VNC_{0}_PASSWORD', matrix.vnc)] }}",
    "${{ secrets[format('PLAYARR_VNC_{0}_PASSWORD', matrix.vnc)] || 'selftest1' }}",
  ];
  for (const expr of allowed) {
    assert.equal(hasDisallowedSecretReference(expr), false, `expected allowed: ${expr}`);
  }
  const disallowed = [
    "${{ secrets.PLAYARR_TOKEN }}",
    "${{ secrets.GITHUB_TOKEN }}",
    "${{ secrets['PLAYARR_TOKEN'] }}",
    "${{ secrets[env.SECRET_NAME] }}",
    "${{ secrets[format('PLAYARR_{0}_TOKEN', matrix.name)] }}",
    "${{ secrets[format('PLAYARR_VNC_{0}_PASSWORD', matrix.other)] }}",
    "${{ toJSON(secrets) }}",
    "    secrets: inherit",
    "${{ secrets.* }}",
    "${{ SECRETS.PLAYARR_TOKEN }}",
    "${{ Secrets['PLAYARR_TOKEN'] }}",
    "${{ secrets ['X'] }}",
    "${{ secrets .X }}",
    "${{ secrets. X }}",
  ];
  for (const expr of disallowed) {
    assert.equal(hasDisallowedSecretReference(expr), true, `expected disallowed: ${expr}`);
  }
});

test("diff.mjs marks screens in calendar-invalid.json as unpinned-invalid and unscored", () => {
  const baseOut = process.env.PLAYARR_PARITY_TEST_OUT;
  assert.ok(baseOut, "PLAYARR_PARITY_TEST_OUT must be set");
  const dir = join(baseOut, `calendar-invalid-${process.pid}-${Date.now()}`);
  const refDir = join(dir, "ref");
  const candDir = join(dir, "cand");
  const reportDir = join(dir, "report");
  try {
    mkdirSync(join(refDir, "tv", "dark"), { recursive: true });
    mkdirSync(join(candDir, "tv", "dark"), { recursive: true });
    const img = makeSolidPng(16, 16, [30, 30, 30, 255]);
    writeFileSync(join(refDir, "tv", "dark", "calendar.png"), img);
    writeFileSync(join(candDir, "tv", "dark", "calendar.png"), img);
    writeFileSync(
      join(candDir, "tv", "calendar-invalid.json"),
      JSON.stringify({ clock: "unpinned", reason: "PARITY_STABLE=0", screens: ["calendar"] }),
    );
    const res = spawnSync(
      process.execPath,
      [join(here, "diff.mjs"), "--ref", refDir, "--cand", candDir, "--layout", "tv", "--theme", "dark", "--screens", "calendar", "--out", reportDir, "--fail"],
      { encoding: "utf8" },
    );
    assert.equal(res.status, 1, "unpinned-invalid screen must not pass --fail");
    const report = JSON.parse(readFileSync(join(reportDir, "report.json"), "utf8"));
    const row = report.themes.dark.find((r) => r.id === "calendar");
    assert.equal(row.status, "unpinned-invalid");
    assert.equal(row.scored, false);
    assert.equal(row.mismatchPercent, null);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
