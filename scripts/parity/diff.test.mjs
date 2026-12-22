import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { PNG } from "pngjs";
import { comparePngs } from "./diff.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const scratchRoot = process.env.PLAYARR_PARITY_TEST_OUT;

function makePng(width, height, rgba = [16, 16, 16, 255]) {
  const png = new PNG({ width, height });
  for (let i = 0; i < width * height; i += 1) {
    const o = i * 4;
    png.data[o] = rgba[0];
    png.data[o + 1] = rgba[1];
    png.data[o + 2] = rgba[2];
    png.data[o + 3] = rgba[3];
  }
  return png;
}

function paintRect(png, [x, y, w, h], rgba) {
  for (let yy = y; yy < y + h; yy += 1) {
    for (let xx = x; xx < x + w; xx += 1) {
      const o = (yy * png.width + xx) * 4;
      png.data[o] = rgba[0];
      png.data[o + 1] = rgba[1];
      png.data[o + 2] = rgba[2];
      png.data[o + 3] = rgba[3];
    }
  }
}

test("comparePngs divides mismatch by compared pixels only and checks per-region limits", () => {
  const ref = makePng(1920, 1080);
  const cand = makePng(1920, 1080);
  // Top-right player control compare region (220x90) is white in reference, empty in candidate.
  paintRect(ref, [1660, 20, 220, 90], [255, 255, 255, 255]);
  const kept = [[1660, 20, 220, 90], [0, 900, 1920, 180]];
  const res = comparePngs(ref, cand, { kept, dpr: 1, threshold: 0.1, maxPct: 1, maxRegionPct: 1, maxClusterPx: 2500 });

  const expectedCompared = 220 * 90 + 1920 * 180;
  assert.equal(res.comparedPixels, expectedCompared);
  assert.equal(res.totalPixels, 1920 * 1080);
  assert.equal(res.status, "fail");
  assert.ok(res.mismatchPercent > 5, `expected >5% over compared area, got ${res.mismatchPercent}`);
  assert.equal(res.regions.length, 2);
  assert.equal(res.regions[0].status, "fail");
  assert.equal(res.regions[0].mismatchPercent, 100);
  assert.equal(res.regions[1].status, "pass");
  assert.equal(res.regions[1].mismatchPercent, 0);
  assert.ok(res.failReasons.includes("overall-mismatch"));
  assert.ok(res.failReasons.includes("region-mismatch"));
  assert.ok(res.failReasons.includes("connected-area"));
});

test("comparePngs fails when a 200x100 button is missing even though overall mismatch is under 1%", () => {
  const ref = makePng(1920, 1080);
  const cand = makePng(1920, 1080);
  paintRect(ref, [100, 100, 200, 100], [255, 255, 255, 255]);
  const res = comparePngs(ref, cand, { dpr: 1, threshold: 0.1, maxPct: 1, maxClusterPx: 2500 });

  assert.ok(res.mismatchPercent < 1, `expected <1% full screen, got ${res.mismatchPercent}`);
  assert.equal(res.largestConnectedMismatchPixels, 200 * 100);
  assert.equal(res.status, "fail");
  assert.deepEqual(res.failReasons, ["connected-area"]);
});

test("diff.mjs CLI records comparedPixels, regions, and chromeOnlyFallback in report.json and exits 1 on --fail", () => {
  assert.ok(scratchRoot, "PLAYARR_PARITY_TEST_OUT must be set");
  const work = join(scratchRoot, `diff-test-${process.pid}-${Date.now()}`);
  const refDir = join(work, "ref", "tv", "dark");
  const candDir = join(work, "cand", "tv", "dark");
  const outDir = join(work, "out");
  mkdirSync(refDir, { recursive: true });
  mkdirSync(candDir, { recursive: true });

  try {
    const refPlayer = makePng(1920, 1080);
    const candPlayer = makePng(1920, 1080);
    paintRect(refPlayer, [1660, 20, 220, 90], [255, 255, 255, 255]);
    writeFileSync(join(refDir, "player-controls.png"), PNG.sync.write(refPlayer));
    writeFileSync(join(candDir, "player-controls.png"), PNG.sync.write(candPlayer));

    const refHome = makePng(1920, 1080);
    const candHome = makePng(1920, 1080);
    writeFileSync(join(refDir, "home.png"), PNG.sync.write(refHome));
    writeFileSync(join(candDir, "home.png"), PNG.sync.write(candHome));

    let exitCode = 0;
    try {
      execFileSync(process.execPath, [
        join(here, "diff.mjs"),
        "--ref", join(work, "ref"),
        "--cand", join(work, "cand"),
        "--layout", "tv",
        "--theme", "dark",
        "--screens", "player-controls,home",
        "--chrome-only",
        "--out", outDir,
        "--fail",
      ], { stdio: "pipe" });
    } catch (error) {
      exitCode = error.status;
    }
    assert.equal(exitCode, 1);

    const report = JSON.parse(readFileSync(join(outDir, "report.json"), "utf8"));
    const rows = report.themes.dark;
    const playerRow = rows.find((r) => r.id === "player-controls");
    const homeRow = rows.find((r) => r.id === "home");
    assert.equal(playerRow.status, "fail");
    assert.equal(playerRow.comparedPixels, 220 * 90 + 1920 * 180);
    assert.equal(playerRow.regions.length, 2);
    assert.equal(playerRow.chromeOnlyFallback, undefined);
    assert.equal(homeRow.status, "pass");
    assert.equal(homeRow.chromeOnlyFallback, true);
    assert.equal(homeRow.comparedPixels, 1920 * 1080);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});
