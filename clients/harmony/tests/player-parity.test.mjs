import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const inputPath = path.join(here, "..", "entry", "src", "main", "ets", "player", "PlayerInput.ets");
const playerPath = path.join(here, "..", "entry", "src", "main", "ets", "pages", "Player.ets");

test("shouldToggleOnConfirm returns false when controls are hidden", () => {
  const source = fs.readFileSync(inputPath, "utf8");
  assert.match(source, /export function shouldToggleOnConfirm\(controlsVisible: boolean\): boolean \{\s*return controlsVisible;\s*\}/);
});

test("Player.ets guards confirm with shouldToggleOnConfirm and keeps Original bitrate floor", () => {
  const source = fs.readFileSync(playerPath, "utf8");
  assert.match(source, /shouldToggleOnConfirm\(this\.controlsVisible\)/);
  assert.match(source, /bps >= 50000 \? 'Original \\u00b7 ' \+ \(bps \/ 1000000\)\.toFixed\(1\) \+ ' Mbps' : 'Original'/);
});
