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
