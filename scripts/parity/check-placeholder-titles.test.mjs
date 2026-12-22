import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { MOVIES as STATIC_MOVIES, SERIES as STATIC_SERIES, ARTISTS as STATIC_ARTISTS } from "./static/catalogue.mjs";
import { MOVIES as FIXTURE_MOVIES, SERIES as FIXTURE_SERIES } from "../fixtures/catalog.mjs";
import { validateExpected } from "./suite-lib.mjs";

const ALLOWED_TITLES = new Set(
  [...STATIC_MOVIES, ...STATIC_SERIES, ...STATIC_ARTISTS, ...FIXTURE_MOVIES, ...FIXTURE_SERIES]
    .map((item) => item.title.toLowerCase()),
);

test("suite.json contains no hardcoded media titles", () => {
  const suite = JSON.parse(readFileSync(new URL("./suite.json", import.meta.url), "utf8"));
  for (const screen of suite.screens ?? []) {
    assert.equal("title" in screen, false, `screen ${screen.id} must not hardcode a media title`);
  }
  for (const [key, media] of Object.entries(suite.downloadMedia ?? {})) {
    assert.equal("title" in media, false, `downloadMedia.${key} must not hardcode a media title`);
  }
});

test("screens.json route placeholders reference only approved fixture or static catalogue titles", () => {
  const screens = JSON.parse(readFileSync(new URL("./screens.json", import.meta.url), "utf8"));
  for (const screen of screens.screens ?? []) {
    for (const match of String(screen.route ?? "").matchAll(/\{(?:movie|series|file):([^}]+)\}/g)) {
      const title = match[1].trim().toLowerCase();
      assert.ok(ALLOWED_TITLES.has(title), `screens.json ${screen.id} references unknown title ${JSON.stringify(match[1])}`);
    }
  }
});

test("committed parity expected references use only approved placeholder catalogue titles", () => {
  const suite = JSON.parse(readFileSync(new URL("./suite.json", import.meta.url), "utf8"));
  for (const file of ["./expected.web.json", "./expected.static.json"]) {
    const expected = JSON.parse(readFileSync(new URL(file, import.meta.url), "utf8"));
    const errors = validateExpected(suite, expected, { allowedTitles: ALLOWED_TITLES });
    assert.deepEqual(errors, [], `${file} contains invalid or non-catalogue titles: ${errors.join("; ")}`);
  }
});
