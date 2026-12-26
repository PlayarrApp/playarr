"""Maps U+25BA to the U+25B6 outline in rawfile/fonts/PlayarrGlyphs.ttf.

U+25B6 has an emoji form, and HarmonyOS draws that form from its system font when this font is not loaded (as in the public
Previewer). U+25BA is the same triangle without one, so design/Typography.ets draws the play arrow with it. Safe to run again. Needs fontTools.

usage: add-play-glyph.py
"""
from pathlib import Path

from fontTools.ttLib import TTFont

FONT = Path(__file__).resolve().parents[1] / "entry/src/main/resources/rawfile/fonts/PlayarrGlyphs.ttf"

if __name__ == "__main__":
    font = TTFont(FONT, recalcTimestamp=False)
    for table in font["cmap"].tables:
        if table.isUnicode():
            table.cmap[0x25BA] = table.cmap[0x25B6]
    font.save(FONT)
