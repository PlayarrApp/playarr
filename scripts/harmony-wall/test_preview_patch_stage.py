"""Runs the whole preview patch stage on the current client sources: every patch asserts its anchors, so a client change that
moves one fails here and not in the hosted preview build."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


HERE = Path(__file__).resolve().parent


class PreviewPatchStageTests(unittest.TestCase):
    def patched(self, device, *files):
        with tempfile.TemporaryDirectory() as work:
            result = subprocess.run(["bash", str(HERE / "preview.sh"), "patch", device], env={**os.environ, "WORK": work},
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            return [(Path(work) / "app/entry/src/main/ets" / name).read_text(encoding="utf-8") for name in files]

    def check(self, device, stage):
        index, live_events = self.patched(device, "pages/Index.ets", "net/LiveEventsService.ets")
        self.assertEqual(index.count(".navDestination(this.previewRoutes)"), 1)
        # The fixed stage is the root Stack, after the overlays, so the mini-player and household block align to it.
        self.assertEqual(index.count(stage), 1)
        self.assertGreater(index.index(stage), index.index("HouseholdRemainingBadge({"))
        self.assertGreater(index.index(stage), index.index("MiniPlayerOverlay()"))
        # An open event stream stops the route poll in the Previewer: the preview never opens one.
        self.assertEqual(live_events.count(".setActive("), 1)
        self.assertIn("this.coordinator.setActive(false);", live_events)

    def test_tv(self):
        self.check("tv", ".width(1920)\n    .height(1080)\n    .margin({ left: 240, top: 60 })\n    .clip(false)")

    def test_phone(self):
        self.check("phone", ".width(360)\n    .height(780)\n    .margin({ left: 60, top: 60 })\n    .clip(false)")


if __name__ == "__main__":
    unittest.main()
