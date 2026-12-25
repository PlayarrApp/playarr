"""Regression checks for Roku player reveal, close button, and Original bitrate label parity."""

from pathlib import Path
import re
import unittest

PLAYER_CHROME = Path(__file__).resolve().parent.parent / "components" / "PlayerChrome.brs"


class PlayerParityTests(unittest.TestCase):
    def setUp(self) -> None:
        self.source = PLAYER_CHROME.read_text(encoding="utf-8")

    def test_hidden_controls_reveal_without_pause_or_seek(self) -> None:
        match = re.search(r"if not shown\n(.*?)end if", self.source, re.DOTALL)
        self.assertIsNotNone(match, "playerChromeKey should handle hidden controls explicitly")
        body = match.group(1)
        self.assertNotIn("togglePlayPause", body)
        self.assertNotIn("seekPlayback", body)
        self.assertIn("return true", body)

    def test_dedicated_play_key_still_toggles_playback(self) -> None:
        self.assertRegex(self.source, r'if key = "play"\s+togglePlayPause\(\)\s+return true')

    def test_original_bitrate_label_uses_50kbps_floor(self) -> None:
        self.assertIn(
            'if bps >= 50000 then label = label + " · " + (Int(bps / 100000 + 0.5) / 10).ToStr() + " Mbps"',
            self.source,
        )

    def test_close_button_is_at_top_right(self) -> None:
        self.assertIn("Close player", self.source)
        self.assertIn('{ id: "close", x: 1814, y: 37.8, w: 48, h: 48 }', self.source)


if __name__ == "__main__":
    unittest.main()
