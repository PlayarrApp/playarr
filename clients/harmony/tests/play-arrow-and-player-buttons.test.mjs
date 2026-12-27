import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const main = new URL("../entry/src/main/", import.meta.url);
const read = (path) => readFileSync(new URL(path, main), "utf8");

/** The glyph index a font's Windows Unicode (format 4) character map gives a code point; 0 when it has none. */
function glyphIndex(font, code) {
  const tables = font.readUInt16BE(4);
  let cmap = 0;
  for (let i = 0; i < tables; i++) if (font.toString("latin1", 12 + 16 * i, 16 + 16 * i) === "cmap") cmap = font.readUInt32BE(20 + 16 * i);
  let sub = 0;
  for (let i = 0; i < font.readUInt16BE(cmap + 2); i++) {
    const at = cmap + 4 + 8 * i;
    if (font.readUInt16BE(at) === 3 && font.readUInt16BE(at + 2) === 1) sub = cmap + font.readUInt32BE(at + 4);
  }
  assert.equal(font.readUInt16BE(sub), 4);
  const size = font.readUInt16BE(sub + 6);
  for (let i = 0; i < size; i += 2) {
    const start = sub + 16 + size + i;
    if (font.readUInt16BE(sub + 14 + i) < code) continue;
    if (font.readUInt16BE(start) > code) return 0;
    const delta = font.readUInt16BE(start + size), offset = font.readUInt16BE(start + 2 * size);
    if (offset === 0) return (code + delta) & 0xffff;
    const glyph = font.readUInt16BE(start + 2 * size + offset + 2 * (code - font.readUInt16BE(start)));
    return glyph === 0 ? 0 : (glyph + delta) & 0xffff;
  }
  return 0;
}

test("the play arrow is drawn with a character that has no emoji form", () => {
  assert.match(read("ets/design/Typography.ets"), /return glyph === '\\u25B6' \? '\\u25BA' : glyph;/);
  const font = readFileSync(new URL("resources/rawfile/fonts/PlayarrGlyphs.ttf", main));
  assert.notEqual(glyphIndex(font, 0x25b6), 0);
  assert.equal(glyphIndex(font, 0x25ba), glyphIndex(font, 0x25b6), "U+25BA must draw web's U+25B6 outline");
});

test("the player buttons refresh what changes after they are created", () => {
  const button = read("ets/player/PlayerChrome.ets").match(/struct ChromeButton \{[\s\S]*?\n  build\(\)/)[0];
  for (const field of ["nodeName", "isPlaying", "active"]) assert.match(button, new RegExp(`@Prop ${field}:`), field);
});
